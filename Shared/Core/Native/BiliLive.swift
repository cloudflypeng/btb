import Compression
import Foundation

// MARK: - Wire protocol

/// The Bilibili live danmaku packet framing and command helpers.
///
/// Every frame is a 16-byte big-endian header followed by a body:
///   [0..4)   total packet length (header + body)
///   [4..6)   header length (16)
///   [6..8)   protocol version (0/1 plain, 2 zlib, 3 brotli)
///   [8..12)  operation code
///   [12..16) sequence number
private enum BiliLiveProtocol {
    static let opHeartbeat = 2
    static let opHeartbeatReply = 3
    static let opMessage = 5
    static let opAuth = 7
    static let opAuthReply = 8

    static let maxFrameDepth = 4
    static let maxDecompressedBytes = 32 << 20

    /// Builds one framed packet, the way Go's `makePacket` does.
    static func makePacket(protoVer: Int, op: Int, sequence: UInt32, body: Data) -> Data {
        var packet = Data(count: 16 + body.count)
        packet.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            base.storeBytes(of: UInt32(16 + body.count).bigEndian, toByteOffset: 0, as: UInt32.self)
            base.storeBytes(of: UInt16(16).bigEndian, toByteOffset: 4, as: UInt16.self)
            base.storeBytes(of: UInt16(protoVer).bigEndian, toByteOffset: 6, as: UInt16.self)
            base.storeBytes(of: UInt32(op).bigEndian, toByteOffset: 8, as: UInt32.self)
            base.storeBytes(of: sequence.bigEndian, toByteOffset: 12, as: UInt32.self)
            if !body.isEmpty {
                body.withUnsafeBytes { source in
                    if let sourceBase = source.baseAddress {
                        base.advanced(by: 16).copyMemory(from: sourceBase, byteCount: body.count)
                    }
                }
            }
        }
        return packet
    }

    static func uint16(_ data: Data, at offset: Int) -> UInt16 {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self).bigEndian }
    }

    static func uint32(_ data: Data, at offset: Int) -> UInt32 {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian }
    }

    /// zlib-wrapped deflate (RFC 1950), the same stream Go's `compress/zlib`
    /// reads. Uses Apple's Compression framework, capped at 32 MiB like Go.
    static func zlibDecompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        var capacity = min(max(64 << 10, data.count * 8), maxDecompressedBytes)
        while true {
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
            defer { buffer.deallocate() }
            let written = data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
                return compression_decode_buffer(buffer, capacity, base, raw.count, nil, COMPRESSION_ZLIB)
            }
            if written > 0 {
                return Data(bytes: buffer, count: written)
            }
            if capacity >= maxDecompressedBytes { return nil }
            capacity = min(capacity * 2, maxDecompressedBytes)
        }
    }

    /// Extracts the `danmaku` summary Go attaches to `DANMU_MSG` commands.
    static func summarizeDanmaku(_ data: [String: JSONValue]) -> [String: JSONValue]? {
        guard let info = data["info"]?.arrayValue, info.count >= 2 else { return nil }
        var summary: [String: JSONValue] = ["text": .string(info[1].stringValue ?? "")]
        guard let first = info[0].arrayValue else { return summary }

        if first.count > 15, let content = first[15].objectValue {
            if let extra = content["extra"]?.stringValue, !extra.isEmpty,
               let parsed = try? JSONDecoder().decode(JSONValue.self, from: Data(extra.utf8)),
               let extraMap = parsed.objectValue {
                if let id = extraMap["id_str"] { summary["id"] = id }
                if let dmType = extraMap["dm_type"] { summary["dm_type"] = dmType }
            }
            if let user = content["user"]?.objectValue {
                if let uid = user["uid"] { summary["uid"] = uid }
                if let base = user["base"]?.objectValue, let name = base["name"] {
                    summary["uname"] = name
                }
            }
        }
        if first.count > 3 {
            summary["fontsize"] = first[2]
            summary["color"] = first[3]
        }
        if first.count > 9 {
            summary["mode"] = first[9]
        }
        if info.count > 2, let second = info[2].arrayValue, second.count >= 2 {
            if summary["uid"] == nil { summary["uid"] = second[0] }
            if summary["uname"] == nil { summary["uname"] = second[1] }
        }
        return summary
    }
}

// MARK: - Live client

/// The Result of `live.connect`, matching Go's `live.ConnectInfo`.
struct BiliLiveConnectInfo: Sendable {
    let roomID: Int64
    var host: String
    var token: String
    let uid: Int64

    var json: JSONValue {
        var map: [String: JSONValue] = [
            "room_id": .integer(roomID),
            "host": .string(host),
            "uid": .integer(uid),
        ]
        if !token.isEmpty {
            map["token"] = .string(token)
        }
        return .object(map)
    }
}

/// The native Bilibili live danmaku WebSocket client.
///
/// Mirrors `bbcore/internal/live/live.go`: fetch a WBI-signed danmu token,
/// dial `wss://<host>:<wss_port>/sub`, send the auth packet, send a heartbeat
/// every 30 seconds, decode the framed packets, emit `event.live.*` as
/// `CoreEvent` values, and reconnect with exponential backoff.
actor BiliLiveClient {
    private static let initialBackoff: UInt64 = 1_000_000_000
    private static let maxBackoff: UInt64 = 30_000_000_000

    /// A tiny Sendable box so the socket can cross into the detached read loop.
    private final class SocketBox: @unchecked Sendable {
        let task: URLSessionWebSocketTask
        init(_ task: URLSessionWebSocketTask) { self.task = task }
    }

    private final class Room {
        let id: Int64
        var info: BiliLiveConnectInfo
        var socket: SocketBox?
        var readerTask: Task<Void, Never>?
        var heartbeatTask: Task<Void, Never>?
        var reconnectTask: Task<Void, Never>?
        var connected: Bool = false
        var backoff: UInt64 = BiliLiveClient.initialBackoff

        init(id: Int64, info: BiliLiveConnectInfo) {
            self.id = id
            self.info = info
        }
    }

    private let client: BiliClient
    private let credentials: BiliCredentialStore
    private let session: URLSession
    private let eventStream: AsyncStream<CoreEvent>
    private let eventContinuation: AsyncStream<CoreEvent>.Continuation
    private var seq: UInt64 = 0
    private var rooms: [Int64: Room] = [:]

    init(client: BiliClient, credentials: BiliCredentialStore) {
        self.client = client
        self.credentials = credentials

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)

        let (stream, continuation) = AsyncStream<CoreEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(256)
        )
        eventStream = stream
        eventContinuation = continuation
    }

    deinit {
        eventContinuation.finish()
    }

    /// The live event stream. `CoreEvent.topic` omits the `event.` prefix so
    /// `CoreEvent.method` is `event.live.connected`, `event.live.disconnected`,
    /// `event.live.popularity` or `event.live.message`, matching the Go core.
    nonisolated func events() -> AsyncStream<CoreEvent> { eventStream }

    /// Starts a danmaku subscription for `roomID`; reconnecting is automatic
    /// until `disconnect(roomID:)`. Calling it twice returns the existing info.
    func connect(roomID: Int64) async throws -> BiliLiveConnectInfo {
        guard roomID > 0 else {
            throw BiliNativeError.transport("room_id must be positive")
        }
        if let existing = rooms[roomID] {
            return existing.info
        }
        let placeholder = BiliLiveConnectInfo(roomID: roomID, host: "", token: "", uid: 0)
        let room = Room(id: roomID, info: placeholder)
        rooms[roomID] = room
        do {
            let dialed = try await dial(roomID: roomID)
            guard rooms[roomID] === room else {
                dialed.socket.task.cancel()
                throw BiliNativeError.transport("danmaku subscription stopped")
            }
            room.info = dialed.info
            room.socket = dialed.socket
            startHeartbeat(roomID: roomID, socket: dialed.socket)
            launchReadLoop(roomID: roomID, socket: dialed.socket)
            return dialed.info
        } catch {
            stopRoom(roomID: roomID)
            throw error
        }
    }

    /// Stops a subscription. Like Go's `Disconnect`, no disconnect event is
    /// emitted for an explicit stop.
    func disconnect(roomID: Int64) -> Bool {
        guard rooms[roomID] != nil else { return false }
        stopRoom(roomID: roomID)
        return true
    }

    /// Active room ids, matching Go's `live.rooms`.
    func activeRooms() -> [Int64] {
        Array(rooms.keys)
    }

    /// Stops every subscription, matching Go's `Manager.Close`.
    func close() {
        for id in rooms.keys {
            stopRoom(roomID: id)
        }
    }

    // MARK: - Dial

    /// Fetches a fresh token, connects to the first reachable server, and
    /// sends the auth packet.
    private func dial(roomID: Int64) async throws -> (info: BiliLiveConnectInfo, socket: SocketBox) {
        let (token, hosts) = try await fetchToken(roomID: roomID)
        let credential = await credentials.active()
        let uid = credential.loggedIn ? credential.mid : 0

        // Auth packet body, framed with opAuth(7) and sequence 1.
        // Go sends "protover": 3, which lets the server pick Brotli (protoVer 3)
        // compressed frames. There is no Brotli decoder in Apple's SDK and no
        // third-party packages are allowed here, so we request "protover": 0
        // (plain/uncompressed frames). zlib frames (protoVer 2) are still
        // decoded defensively; a Brotli frame triggers the Go fallback.
        let authBody: [String: Any] = [
            "roomid": roomID,
            "uid": uid,
            "protover": 0,
            "platform": "web",
            "type": 2,
            "key": token,
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: authBody) else {
            throw BiliNativeError.transport("encode auth packet")
        }
        let authPacket = BiliLiveProtocol.makePacket(
            protoVer: 1,
            op: BiliLiveProtocol.opAuth,
            sequence: 1,
            body: body
        )

        var lastError: Error?
        for candidate in hosts {
            guard let url = URL(string: "wss://\(candidate)/sub") else { continue }
            var request = URLRequest(url: url)
            request.setValue(BiliConstants.userAgentWeb, forHTTPHeaderField: "User-Agent")
            request.setValue(BiliConstants.liveOrigin, forHTTPHeaderField: "Origin")
            let task = session.webSocketTask(with: request)
            task.resume()
            do {
                try await task.send(.data(authPacket))
                let info = BiliLiveConnectInfo(roomID: roomID, host: candidate, token: token, uid: uid)
                return (info, SocketBox(task))
            } catch {
                lastError = error
                task.cancel()
            }
        }
        throw BiliNativeError.transport(
            "connect danmaku servers: \(lastError?.localizedDescription ?? "no hosts")"
        )
    }

    /// WBI-signed `/xlive/web-room/v1/index/getDanmuInfo` call.
    private func fetchToken(roomID: Int64) async throws -> (token: String, hosts: [String]) {
        let result = try await client.call(
            endpoint: "liveRoomDmToken",
            method: "GET",
            query: [
                "id": [String(roomID)],
                "web_location": ["444.8"],
            ],
            headers: ["Referer": "https://live.bilibili.com/\(roomID)"],
            sign: "wbi"
        )
        let code = BiliNativeService.code(result)
        guard code == 0 else {
            let message = result.objectValue?["message"]?.stringValue ?? ""
            throw BiliNativeError.transport("getDanmuInfo code=\(code) message=\(message)")
        }
        guard let data = result.objectValue?["data"]?.objectValue else {
            throw BiliNativeError.transport("getDanmuInfo returned no token/hosts")
        }
        let token = data["token"]?.stringValue ?? ""
        var hosts: [String] = []
        if let list = data["host_list"]?.arrayValue {
            for item in list {
                guard let hostMap = item.objectValue,
                      let host = hostMap["host"]?.stringValue, !host.isEmpty else { continue }
                var port = BiliNativeService.number(hostMap["wss_port"]) ?? 0
                if port == 0 { port = 443 }
                hosts.append("\(host):\(port)")
            }
        }
        guard !token.isEmpty, !hosts.isEmpty else {
            throw BiliNativeError.transport("getDanmuInfo returned no token/hosts")
        }
        return (token, hosts)
    }

    // MARK: - Heartbeat and read loop

    /// Heartbeat every 30 seconds, with the first one after 2 seconds: servers
    /// expect a heartbeat within the first half minute.
    private func startHeartbeat(roomID: Int64, socket: SocketBox) {
        let heartbeat = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            var sequence: UInt32 = 1
            while !Task.isCancelled {
                let packet = BiliLiveProtocol.makePacket(
                    protoVer: 1,
                    op: BiliLiveProtocol.opHeartbeat,
                    sequence: sequence,
                    body: Data()
                )
                sequence &+= 1
                do {
                    try await socket.task.send(.data(packet))
                } catch {
                    return
                }
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
        rooms[roomID]?.heartbeatTask = heartbeat
    }

    /// Reads frames outside the actor so an idle socket never blocks RPCs.
    private func launchReadLoop(roomID: Int64, socket: SocketBox) {
        let reader = Task<Void, Never> { [self] in
            let reason = await BiliLiveClient.readLoop(socket: socket) { data in
                await self.processFrames(roomID: roomID, payload: data, depth: 0)
            }
            await self.handleSocketClosed(roomID: roomID, socket: socket, reason: reason)
        }
        rooms[roomID]?.readerTask = reader
    }

    private static func readLoop(
        socket: SocketBox,
        onFrame: @Sendable (Data) async -> Void
    ) async -> String {
        do {
            while true {
                let message = try await socket.task.receive()
                switch message {
                case .data(let data):
                    await onFrame(data)
                case .string(let text):
                    await onFrame(Data(text.utf8))
                @unknown default:
                    break
                }
            }
        } catch {
            if Task.isCancelled { return "connection closed" }
            return "read: \(error.localizedDescription)"
        }
    }

    private func handleSocketClosed(roomID: Int64, socket: SocketBox, reason: String) async {
        guard let room = rooms[roomID], room.socket === socket else { return }
        room.connected = false
        room.socket = nil
        room.heartbeatTask?.cancel()
        room.heartbeatTask = nil
        let backoff = room.backoff
        room.backoff = min(backoff * 2, BiliLiveClient.maxBackoff)
        emit("live.disconnected", .object([
            "room_id": .integer(roomID),
            "reason": .string(reason),
        ]))
        socket.task.cancel()
        let reconnect = Task<Void, Never> { [self] in
            try? await Task.sleep(nanoseconds: backoff)
            await self.reconnect(roomID: roomID)
        }
        room.reconnectTask = reconnect
    }

    /// Retries dialing with exponential backoff until the room is stopped.
    private func reconnect(roomID: Int64) async {
        guard rooms[roomID] != nil else { return }
        do {
            let dialed = try await dial(roomID: roomID)
            guard let room = rooms[roomID] else {
                dialed.socket.task.cancel()
                return
            }
            room.info = dialed.info
            room.socket = dialed.socket
            room.backoff = BiliLiveClient.initialBackoff
            startHeartbeat(roomID: roomID, socket: dialed.socket)
            launchReadLoop(roomID: roomID, socket: dialed.socket)
        } catch {
            guard let room = rooms[roomID] else { return }
            let backoff = room.backoff
            room.backoff = min(backoff * 2, BiliLiveClient.maxBackoff)
            let reconnect = Task<Void, Never> { [self] in
                try? await Task.sleep(nanoseconds: backoff)
                await self.reconnect(roomID: roomID)
            }
            room.reconnectTask = reconnect
        }
    }

    private func stopRoom(roomID: Int64) {
        guard let room = rooms.removeValue(forKey: roomID) else { return }
        room.connected = false
        room.readerTask?.cancel()
        room.heartbeatTask?.cancel()
        room.reconnectTask?.cancel()
        room.socket?.task.cancel()
    }

    // MARK: - Frame decoding

    /// Walks one WebSocket payload as a sequence of framed packets. Nested
    /// compressed frames are decoded up to depth 4, like Go's `processFrames`.
    private func processFrames(roomID: Int64, payload: Data, depth: Int) {
        if depth > BiliLiveProtocol.maxFrameDepth { return }
        var remaining = payload
        while remaining.count >= 16 {
            let total = Int(BiliLiveProtocol.uint32(remaining, at: 0))
            let headerLen = Int(BiliLiveProtocol.uint16(remaining, at: 4))
            let protoVer = Int(BiliLiveProtocol.uint16(remaining, at: 6))
            let op = Int(BiliLiveProtocol.uint32(remaining, at: 8))
            guard total >= headerLen, total <= remaining.count, headerLen >= 16 else { return }
            let body = remaining[headerLen..<total]

            switch op {
            case BiliLiveProtocol.opHeartbeatReply:
                if body.count >= 4 {
                    let value = BiliLiveProtocol.uint32(body, at: 0)
                    emit("live.popularity", .object([
                        "room_id": .integer(roomID),
                        "value": .integer(Int64(value)),
                    ]))
                }
            case BiliLiveProtocol.opAuthReply:
                rooms[roomID]?.connected = true
                emit("live.connected", .object(["room_id": .integer(roomID)]))
            case BiliLiveProtocol.opMessage:
                switch protoVer {
                case 0, 1:
                    emitCommand(roomID: roomID, body: body)
                case 2:
                    if let decompressed = BiliLiveProtocol.zlibDecompress(body) {
                        processFrames(roomID: roomID, payload: decompressed, depth: depth + 1)
                    }
                case 3:
                    // Brotli needs a third-party decoder that this target does
                    // not have. Auth asks for protover 0 to avoid it; if a
                    // Brotli frame still arrives, drop this room so the caller
                    // falls back to the embedded Go core (which has brotli).
                    handleBrotliFallback(roomID: roomID)
                    return
                default:
                    break
                }
            default:
                break
            }
            remaining = remaining[total...]
        }
    }

    private func handleBrotliFallback(roomID: Int64) {
        guard rooms[roomID] != nil else { return }
        emit("live.disconnected", .object([
            "room_id": .integer(roomID),
            "reason": .string("brotli compression requires embedded Go core"),
        ]))
        stopRoom(roomID: roomID)
    }

    private func emitCommand(roomID: Int64, body: Data) {
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: body),
              case .object(let command) = value else { return }
        let cmd = command["cmd"]?.stringValue ?? ""
        var payload: [String: JSONValue] = [
            "room_id": .integer(roomID),
            "cmd": .string(cmd),
            "data": .object(command),
        ]
        if cmd.hasPrefix("DANMU_MSG"), let summary = BiliLiveProtocol.summarizeDanmaku(command) {
            payload["danmaku"] = .object(summary)
        }
        emit("live.message", .object(payload))
    }

    private func emit(_ topic: String, _ data: JSONValue) {
        seq += 1
        eventContinuation.yield(CoreEvent(
            topic: topic,
            seq: seq,
            timestamp: Int64(Date().timeIntervalSince1970 * 1000),
            data: data
        ))
    }
}

// MARK: - Native service RPC methods

/// Stateful live clients are cached by `BiliClient` identity so repeated
/// `live.connect`/`live.disconnect` calls share the same room subscriptions.
private actor BiliLiveClientPool {
    private var clients: [ObjectIdentifier: BiliLiveClient] = [:]

    func client(for client: BiliClient, credentials: BiliCredentialStore) -> BiliLiveClient {
        let key = ObjectIdentifier(client)
        if let existing = clients[key] { return existing }
        let created = BiliLiveClient(client: client, credentials: credentials)
        clients[key] = created
        return created
    }
}

private let biliLiveClientPool = BiliLiveClientPool()

extension BiliNativeService {
    /// The event stream of the native live client.
    ///
    /// The transport merges it with the embedded core's stream, so the app
    /// sees the live events no matter which core produced them.
    func liveEventStream() async -> AsyncStream<CoreEvent> {
        await biliLiveClientPool.client(for: client, credentials: credentials).events()
    }

    /// `live.following`: followed live rooms (params: page).
    func liveFollowing(_ p: BiliParams) async throws -> JSONValue {
        try await endpoint("liveFollow", p, query: [
            "page": [String(p.int("page", default: 1))],
            "page_size": ["9"],
            "ignoreRecord": ["1"],
            "hit_ab": ["true"],
        ])
    }

    /// `live.send_msg`: sends a danmaku to a room (params: room_id, msg, mode,
    /// color, dm_type, reply_mid, replay_dmid).
    func liveSendMsg(_ p: BiliParams) async throws -> JSONValue {
        guard let roomID = p.id("room_id"), roomID > 0 else {
            throw BiliNativeError.transport("room_id is required")
        }
        let msg = p.string("msg")
        guard !msg.isEmpty else {
            throw BiliNativeError.transport("msg is required")
        }
        let csrf = await credentials.active().csrf
        let form: [String: [String]] = [
            "bubble": ["0"],
            "msg": [msg],
            "color": [String(p.int("color", default: 16777215))],
            "mode": [String(p.int("mode", default: 1))],
            "dm_type": [String(p.int("dm_type", default: 0))],
            "room_type": ["0"],
            "jumpfrom": ["0"],
            "reply_mid": [String(p.int("reply_mid", default: 0))],
            "reply_attr": ["0"],
            "replay_dmid": [p.string("replay_dmid")],
            "statistics": ["{\"appId\":100,\"platform\":5}"],
            "reply_type": ["0"],
            "reply_uname": [""],
            "fontsize": ["25"],
            "rnd": [String(Int64(Date().timeIntervalSince1970))],
            "roomid": [String(roomID)],
            "csrf": [csrf],
            "csrf_token": [csrf],
        ]
        return try await endpoint(
            "sendLiveMsg",
            p,
            method: "POST",
            query: ["web_location": ["444.8"]],
            form: form,
            headers: ["referer": "https://live.bilibili.com/\(roomID)"]
        )
    }

    /// `live.connect`: subscribes to a room's danmaku (params: room_id).
    /// Returns `{"room_id", "host", "token"?, "uid"}`; events are emitted by
    /// `BiliLiveClient.events()`.
    func liveConnect(_ p: BiliParams) async throws -> JSONValue {
        guard let roomID = p.id("room_id"), roomID > 0 else {
            throw BiliNativeError.transport("room_id is required")
        }
        let live = await biliLiveClientPool.client(for: client, credentials: credentials)
        let info = try await live.connect(roomID: roomID)
        return info.json
    }

    /// `live.disconnect`: stops a subscription (params: room_id).
    /// Returns `{"disconnected": Bool}`.
    func liveDisconnect(_ p: BiliParams) async throws -> JSONValue {
        guard let roomID = p.id("room_id"), roomID > 0 else {
            throw BiliNativeError.transport("room_id is required")
        }
        let live = await biliLiveClientPool.client(for: client, credentials: credentials)
        return .object(["disconnected": .bool(await live.disconnect(roomID: roomID))])
    }

    /// `live.play`: prepares a live playback session (params: room_id, qn,
    /// format, codec). Go returns `{"playable": true, "session_id",
    /// "playback_url", "expires_at", "format", "codec", "quality",
    /// "qualities", "room"}` where `session_id` and `playback_url` are created
    /// by the Go HTTP stream gateway (`streamGateway.startLive`), which rewrites
    /// the HLS playlist and proxies its segments. That gateway cannot be
    /// recreated inside `URLSession`, so let the embedded core handle it.
    func livePlay(_ p: BiliParams) async throws -> JSONValue {
        guard let roomID = p.id("room_id"), roomID > 0 else {
            throw BiliNativeError.transport("room_id is required")
        }
        let format = p.string("format").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !format.isEmpty, format != "fmp4", format != "ts" {
            throw BiliNativeError.transport("format must be fmp4 or ts")
        }
        let codec = p.string("codec").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !["", "avc", "hevc", "av1"].contains(codec) {
            throw BiliNativeError.transport("codec must be avc, hevc or av1")
        }
        throw BiliNativeError.needsEmbeddedCore("直播播放需要 Go 核心的 HLS 流网关")
    }
}
