import Foundation
import zlib

// MARK: - Protobuf wire format

/// Minimal hand-written protobuf wire helpers so gRPC metadata and danmaku
/// messages can be encoded/decoded without generated code.
///
/// Mirrors `bbcore/internal/biligrpc/protowire.go`.
private enum BiliProtoWire {
    static let varint = 0
    static let fixed64 = 1
    static let bytes = 2
    static let fixed32 = 5
}

/// Minimal protobuf writer (varint, length-delimited, fixed64 tags).
private struct BiliProtoWriter {
    private var buf: [UInt8] = []

    /// Base-128 little-endian varint, the same layout as `binary.PutUvarint`.
    mutating func varint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            buf.append(UInt8(truncatingIfNeeded: v) | 0x80)
            v >>= 7
        }
        buf.append(UInt8(truncatingIfNeeded: v))
    }

    mutating func tag(_ field: Int, _ wire: Int) {
        varint((UInt64(field) << 3) | UInt64(wire))
    }

    mutating func int(_ field: Int, _ value: Int64) {
        tag(field, BiliProtoWire.varint)
        varint(UInt64(bitPattern: value))
    }

    mutating func uint(_ field: Int, _ value: UInt64) {
        tag(field, BiliProtoWire.varint)
        varint(value)
    }

    mutating func bool(_ field: Int, _ value: Bool) {
        if value {
            uint(field, 1)
        }
    }

    mutating func string(_ field: Int, _ value: String) {
        guard !value.isEmpty else { return }
        let utf8 = Array(value.utf8)
        tag(field, BiliProtoWire.bytes)
        varint(UInt64(utf8.count))
        buf.append(contentsOf: utf8)
    }

    mutating func message(_ field: Int, _ payload: Data) {
        // Go writes an explicit zero-length field when the payload is empty.
        tag(field, BiliProtoWire.bytes)
        varint(UInt64(payload.count))
        buf.append(contentsOf: payload)
    }

    func bytes() -> Data {
        Data(buf)
    }
}

/// Minimal protobuf reader (varint, length-delimited, fixed64, fixed32).
private struct BiliProtoReader {
    private let buf: [UInt8]
    private var pos: Int = 0

    init(_ data: Data) {
        buf = Array(data)
    }

    var done: Bool { pos >= buf.count }

    /// Decodes a base-128 varint (at most 10 bytes), like `binary.Uvarint`.
    mutating func varint() -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        var count = 0
        while pos < buf.count, count < 10 {
            let byte = buf[pos]
            pos += 1
            count += 1
            if count == 10 && byte > 1 {
                return nil
            }
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 {
                return result
            }
            shift += 7
        }
        return nil
    }

    mutating func tag() -> (field: Int, wire: Int)? {
        guard let value = varint() else { return nil }
        return (Int(value >> 3), Int(value & 7))
    }

    mutating func bytesValue() -> Data? {
        guard let length = varint(),
              length <= UInt64(buf.count - pos) else {
            return nil
        }
        let size = Int(length)
        let value = Data(buf[pos..<(pos + size)])
        pos += size
        return value
    }

    mutating func skip(_ wire: Int) -> Bool {
        switch wire {
        case BiliProtoWire.varint:
            return varint() != nil
        case BiliProtoWire.fixed64:
            guard pos + 8 <= buf.count else { return false }
            pos += 8
            return true
        case BiliProtoWire.bytes:
            return bytesValue() != nil
        case BiliProtoWire.fixed32:
            guard pos + 4 <= buf.count else { return false }
            pos += 4
            return true
        default:
            return false
        }
    }
}

// MARK: - DmSegMobile request / reply

/// Hand-written protobuf codecs for the danmaku gRPC service.
///
/// Field numbers mirror `bbcore/internal/biligrpc/typed.go` (from
/// `lib/grpc/bilibili/community/service/dm/v1.pb.dart`).
enum BiliGRPCDanmaku {
    /// The gRPC path for a danmaku segment.
    static let dmSegMobilePath = "/bilibili.community.service.dm.v1.DM/DmSegMobile"

    /// Builds the DmSegMobileReq message.
    static func encodeDmSegMobileReq(cid: Int64, segmentIndex: Int64, danmakuType: Int64) -> Data {
        var w = BiliProtoWriter()
        if cid != 0 {
            w.int(2, cid) // oid
        }
        w.int(3, danmakuType)
        if segmentIndex != 0 {
            w.int(4, segmentIndex)
        }
        return w.bytes()
    }

    /// Converts DmSegMobileReply into JSON-friendly values.
    static func decodeDmSegMobileReply(_ payload: Data) throws -> JSONValue {
        var result: [String: JSONValue] = ["elems": .array([])]
        var elems: [JSONValue] = []
        elems.reserveCapacity(256)
        var r = BiliProtoReader(payload)
        while !r.done {
            guard let (field, wire) = r.tag() else {
                throw BiliNativeError.transport("invalid protobuf tag")
            }
            if field == 1 && wire == BiliProtoWire.bytes {
                guard let elemBytes = r.bytesValue() else {
                    throw BiliNativeError.transport("invalid danmaku elem")
                }
                elems.append(decodeDanmakuElem(elemBytes))
                continue
            }
            if wire == BiliProtoWire.varint && (field == 2 || field == 3 || field == 6) {
                guard let value = r.varint() else {
                    throw BiliNativeError.transport("invalid protobuf varint")
                }
                if field == 2 {
                    result["state"] = .integer(Int64(bitPattern: value))
                }
                continue
            }
            if !r.skip(wire) {
                throw BiliNativeError.transport("invalid protobuf wire type \(wire)")
            }
        }
        result["elems"] = .array(elems)
        return .object(result)
    }

    /// Decodes one `DanmakuElem` message; a malformed field stops decoding and
    /// returns the fields decoded so far, matching the Go behaviour.
    private static func decodeDanmakuElem(_ payload: Data) -> JSONValue {
        var elem: [String: JSONValue] = [:]
        var r = BiliProtoReader(payload)
        while !r.done {
            guard let (field, wire) = r.tag() else { return .object(elem) }
            switch field {
            case 1, 2, 3, 4, 5, 8, 9, 11, 13, 15, 24, 25, 26, 27, 100:
                if wire != BiliProtoWire.varint {
                    if !r.skip(wire) { return .object(elem) }
                    continue
                }
                guard let value = r.varint() else { return .object(elem) }
                let key = danmakuVarintKey(field)
                if field == 101 {
                    elem["is_self"] = .bool(value != 0)
                } else {
                    elem[key] = .integer(Int64(bitPattern: value))
                }
            case 6, 7, 10, 12, 22, 23:
                if wire != BiliProtoWire.bytes {
                    if !r.skip(wire) { return .object(elem) }
                    continue
                }
                guard let value = r.bytesValue() else { return .object(elem) }
                let key = danmakuStringKey(field)
                if !key.isEmpty {
                    elem[key] = .string(String(decoding: value, as: UTF8.self))
                }
            default:
                if field == 101 && wire == BiliProtoWire.varint {
                    guard let value = r.varint() else { return .object(elem) }
                    elem["is_self"] = .bool(value != 0)
                    continue
                }
                if !r.skip(wire) { return .object(elem) }
            }
        }
        return .object(elem)
    }

    private static func danmakuVarintKey(_ field: Int) -> String {
        switch field {
        case 1: return "id"
        case 2: return "progress"
        case 3: return "mode"
        case 4: return "fontsize"
        case 5: return "color"
        case 8: return "ctime"
        case 9: return "weight"
        case 11: return "pool"
        case 13: return "attr"
        case 15: return "like_count"
        case 24: return "colorful"
        case 25: return "type"
        case 26: return "oid"
        case 27: return "dm_from"
        case 100: return "count"
        default: return "field_\(field)"
        }
    }

    private static func danmakuStringKey(_ field: Int) -> String {
        switch field {
        case 6: return "mid_hash"
        case 7: return "content"
        case 10: return "action"
        case 12: return "id_str"
        case 22: return "animation"
        case 23: return "extra"
        default: return ""
        }
    }
}

// MARK: - gRPC metadata headers

/// Builds the Bilibili gRPC metadata headers from a credential, mirroring
/// `biligrpc.Headers` and PiliPlus `utils/accounts/grpc_headers.dart`.
private enum BiliGRPCMetadata {
    /// Client identifiers from `bbcore/internal/bili/constants.go`.
    private static let userAgent = "Mozilla/5.0 BiliDroid/2.0.1 (bbcallen@gmail.com) os/android model/android_hd mobi_app/android_hd build/2001100 channel/master innerVer/2001100 osVer/15 network/2"
    private static let traceIDDefault = "11111111111111111111111111111111:1111111111111111:0:0"
    private static let grpcBuild: Int64 = 2001100
    private static let grpcVersionName = "2.0.1"
    private static let grpcChannel = "master"
    private static let grpcMobiApp = "android_hd"
    private static let grpcDevice = "android"
    private static let grpcOSVersion = "15"
    private static let grpcAppID: Int64 = 5

    static func headers(credential: BiliCredential) -> [String: String] {
        let accessKey = credential.accessKey
        let buvid = credential.buvid
        let mid = credential.mid

        var metadata = BiliProtoWriter()
        metadata.string(1, accessKey)
        metadata.string(2, grpcMobiApp)
        metadata.string(3, grpcDevice)
        metadata.int(4, grpcBuild)
        metadata.string(5, grpcChannel)
        metadata.string(6, buvid)
        metadata.string(7, grpcDevice)

        var device = BiliProtoWriter()
        device.int(1, grpcAppID)
        device.int(2, grpcBuild)
        device.string(3, buvid)
        device.string(4, grpcMobiApp)
        device.string(5, grpcDevice)
        device.string(6, grpcDevice)
        device.string(7, grpcChannel)
        device.string(8, grpcDevice)
        device.string(9, grpcDevice)
        device.string(10, grpcOSVersion)
        device.string(13, grpcVersionName)

        var fawkes = BiliProtoWriter()
        fawkes.string(1, grpcMobiApp)
        fawkes.string(2, "prod")
        fawkes.string(3, randomString(8))

        var localeIds = BiliProtoWriter()
        localeIds.string(1, "zh")
        localeIds.string(2, "Hans")
        localeIds.string(3, "CN")
        var locale = BiliProtoWriter()
        locale.message(1, localeIds.bytes())
        locale.message(2, localeIds.bytes())
        locale.string(4, "Asia/Shanghai")

        var network = BiliProtoWriter()
        network.uint(1, 1) // NetworkType.WIFI

        var headers: [String: String] = [
            "user-agent": userAgent,
            "x-bili-gaia-vtoken": "",
            "x-bili-aurora-zone": "",
            "x-bili-trace-id": traceIDDefault,
            "bili-http-engine": "cronet",
            "x-bili-network-bin": network.bytes().base64EncodedString(),
            "x-bili-locale-bin": locale.bytes().base64EncodedString(),
            "x-bili-exps-bin": "",
            "x-bili-fawkes-req-bin": fawkes.bytes().base64EncodedString(),
            "x-bili-device-bin": device.bytes().base64EncodedString(),
            "x-bili-metadata-bin": metadata.bytes().base64EncodedString(),
            "buvid": buvid,
        ]
        if !accessKey.isEmpty {
            headers["authorization"] = "identify_v1 " + accessKey
        }
        if mid != 0 {
            headers["x-bili-mid"] = String(mid)
        }
        return headers
    }

    private static func randomString(_ count: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".utf8)
        var bytes = [UInt8]()
        bytes.reserveCapacity(count)
        for _ in 0..<count {
            bytes.append(alphabet[Int(UInt8.random(in: 0...255)) % alphabet.count])
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}

// MARK: - gRPC framing and gzip

/// gRPC message framing over HTTP/2, mirroring `bbcore/internal/biligrpc/client.go`.
private enum BiliGRPCFrame {
    /// 64 MiB cap on the response body, matching `io.LimitReader(resp.Body, 64<<20)`.
    static let maxResponseBytes = 64 << 20

    /// Wraps a protobuf message in the gRPC 5-byte prefix.
    static func frame(_ payload: Data, compress: Bool) throws -> Data {
        let message = compress ? try gzipCompress(payload) : payload
        var out = Data()
        out.reserveCapacity(5 + message.count)
        out.append(compress ? 1 : 0)
        var length = UInt32(message.count).bigEndian
        withUnsafeBytes(of: &length) { out.append(contentsOf: $0) }
        out.append(message)
        return out
    }

    /// Parses the response frames: 1-byte compressed flag + 4-byte big-endian
    /// length + message bytes, gunzipping compressed frames.
    static func parseFrames(_ raw: Data) throws -> Data {
        var offset = 0
        var message = Data()
        while offset + 5 <= raw.count {
            let flag = raw[offset]
            // 4-byte big-endian length prefix.
            let size = (Int(raw[offset + 1]) << 24)
                | (Int(raw[offset + 2]) << 16)
                | (Int(raw[offset + 3]) << 8)
                | Int(raw[offset + 4])
            guard size <= raw.count - offset - 5 else { break }
            var payload = Data(raw[(offset + 5)..<(offset + 5 + size)])
            if flag & 1 == 1 {
                payload = try gzipDecompress(payload)
            }
            message.append(payload)
            offset += 5 + size
        }
        return message
    }

    /// gRPC percent-encodes trailer messages.
    static func decodeGrpcMessage(_ msg: String) -> String {
        let bytes = Array(msg.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 0x25 /* % */, i + 2 < bytes.count,
               let high = hexValue(bytes[i + 1]), let low = hexValue(bytes[i + 2]) {
                out.append((high << 4) | low)
                i += 3
                continue
            }
            out.append(bytes[i])
            i += 1
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30
        case 0x41...0x46: return byte - 0x41 + 10
        case 0x61...0x66: return byte - 0x61 + 10
        default: return nil
        }
    }

    /// gzip deflate via zlib (windowBits 15 + 16 = gzip wrapper).
    private static func gzipCompress(_ data: Data) throws -> Data {
        var stream = z_stream()
        let initResult = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            15 + 16,
            8,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initResult == Z_OK else {
            throw BiliNativeError.transport("gzip init failed: \(initResult)")
        }
        defer { _ = deflateEnd(&stream) }

        var input = [UInt8](data)
        let inputCount = input.count
        let chunkSize = 16 * 1024
        return try input.withUnsafeMutableBytes { inBuf -> Data in
            stream.next_in = inBuf.bindMemory(to: Bytef.self).baseAddress
            stream.avail_in = uInt(inputCount)
            var out = Data()
            var chunk = [UInt8](repeating: 0, count: chunkSize)
            while true {
                let status = chunk.withUnsafeMutableBytes { outBuf -> Int32 in
                    stream.next_out = outBuf.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    return deflate(&stream, Z_FINISH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    out.append(contentsOf: chunk[0..<produced])
                }
                if status == Z_STREAM_END { return out }
                guard status == Z_OK else {
                    throw BiliNativeError.transport("gzip compress failed: \(status)")
                }
            }
        }
    }

    /// gzip inflate via zlib (windowBits 15 + 16 = gzip wrapper).
    private static func gzipDecompress(_ data: Data) throws -> Data {
        var stream = z_stream()
        let initResult = inflateInit2_(
            &stream,
            15 + 16,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initResult == Z_OK else {
            throw BiliNativeError.transport("gunzip grpc response: \(initResult)")
        }
        defer { _ = inflateEnd(&stream) }

        var input = [UInt8](data)
        let inputCount = input.count
        let chunkSize = 16 * 1024
        return try input.withUnsafeMutableBytes { inBuf -> Data in
            stream.next_in = inBuf.bindMemory(to: Bytef.self).baseAddress
            stream.avail_in = uInt(inputCount)
            var out = Data()
            var chunk = [UInt8](repeating: 0, count: chunkSize)
            while true {
                let status = chunk.withUnsafeMutableBytes { outBuf -> Int32 in
                    stream.next_out = outBuf.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    out.append(contentsOf: chunk[0..<produced])
                }
                if status == Z_STREAM_END { return out }
                guard status == Z_OK else {
                    throw BiliNativeError.transport("read gzip grpc response: \(status)")
                }
            }
        }
    }
}

// MARK: - gRPC client

/// One unary gRPC response, mirroring `biligrpc.Result`.
private struct BiliGRPCResult {
    let status: Int
    let grpcStatus: Int
    let grpcMessage: String
    let message: Data
    let messageB64: String
    let header: [String: String]
    let trailers: [String: String]
}

/// Calls Bilibili gRPC endpoints over HTTP/2 with protobuf payloads.
///
/// `URLSession` negotiates h2 automatically for https via ALPN; there is no
/// public API to pin the protocol, so we set the gRPC content type and
/// `TE: trailers` the same way the Go `net/http` client does.
private struct BiliGRPCClient: Sendable {
    static let shared = BiliGRPCClient()

    /// The gRPC host from `biligrpc/client.go` (`BiliBase.url(for: "app")`).
    private let host = BiliBase.url(for: "app")

    let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 8
        session = URLSession(configuration: configuration)
    }

    /// Performs a unary gRPC request.
    func call(path: String, payload: Data, credential: BiliCredential) async throws -> BiliGRPCResult {
        guard path.hasPrefix("/") else {
            throw BiliNativeError.transport("grpc path must start with /: \(path)")
        }
        // Default: compress payloads larger than 64 bytes.
        let body = try BiliGRPCFrame.frame(payload, compress: payload.count > 64)
        guard let url = URL(string: host + path) else {
            throw BiliNativeError.transport("grpc url invalid: \(path)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        for (name, value) in BiliGRPCMetadata.headers(credential: credential) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.setValue("application/grpc", forHTTPHeaderField: "Content-Type")
        request.setValue("trailers", forHTTPHeaderField: "TE")
        request.setValue("gzip", forHTTPHeaderField: "grpc-encoding")
        request.setValue("gzip,identity", forHTTPHeaderField: "gzip-accept-encoding")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw BiliNativeError.transport("grpc \(path): \(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse else {
            throw BiliNativeError.invalidResponse
        }
        if data.count > BiliGRPCFrame.maxResponseBytes {
            throw BiliNativeError.transport("read grpc body: response too large")
        }

        // HTTP/2 trailers are merged into `allHeaderFields` once the body
        // completes; Go checks Trailer first and then Header.
        let statusRaw = Self.headerValue(http, "Grpc-Status")
        var grpcMessage = Self.headerValue(http, "Grpc-Message")
        let grpcStatus = statusRaw.isEmpty ? 0 : (Int(statusRaw.trimmingCharacters(in: .whitespaces)) ?? 0)
        if grpcStatus != 0 && !grpcMessage.isEmpty {
            grpcMessage = BiliGRPCFrame.decodeGrpcMessage(grpcMessage)
        }
        let message = try BiliGRPCFrame.parseFrames(data)
        return BiliGRPCResult(
            status: http.statusCode,
            grpcStatus: grpcStatus,
            grpcMessage: grpcMessage,
            message: message,
            messageB64: message.base64EncodedString(),
            header: Self.flattenHeader(http.allHeaderFields),
            trailers: [:]
        )
    }

    private static func headerValue(_ response: HTTPURLResponse, _ name: String) -> String {
        if let value = response.value(forHTTPHeaderField: name), !value.isEmpty {
            return value
        }
        let lower = name.lowercased()
        for (key, value) in response.allHeaderFields {
            if (key as? String)?.lowercased() == lower, let text = value as? String {
                return text
            }
        }
        return ""
    }

    private static func flattenHeader(_ fields: [AnyHashable: Any]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in fields {
            if let name = key as? String { out[name.lowercased()] = "\(value)" }
        }
        return out
    }
}

// MARK: - BiliNativeService danmaku gRPC handlers

extension BiliNativeService {
    /// "danmaku.seg": Danmaku segment via gRPC, decoded.
    func danmakuSeg(_ p: BiliParams) async throws -> JSONValue {
        guard let cid = p.id("cid"), cid > 0 else {
            throw BiliNativeError.transport("cid is required")
        }
        let segment = p.int("segment_index", default: 1)
        let danmakuType = p.int("type", default: 1)
        let credential = try await grpcCredential(p)
        let res = try await BiliGRPCClient.shared.call(
            path: BiliGRPCDanmaku.dmSegMobilePath,
            payload: BiliGRPCDanmaku.encodeDmSegMobileReq(
                cid: cid,
                segmentIndex: segment,
                danmakuType: danmakuType
            ),
            credential: credential
        )
        if res.grpcStatus != 0 {
            return .object([
                "grpc_status": .integer(Int64(res.grpcStatus)),
                "grpc_message": .string(res.grpcMessage),
                "cid": .integer(cid),
                "segment": .integer(segment),
            ])
        }
        return try BiliGRPCDanmaku.decodeDmSegMobileReply(res.message)
    }

    /// "danmaku.seg_raw": Danmaku segment via gRPC, raw protobuf.
    func danmakuSegRaw(_ p: BiliParams) async throws -> JSONValue {
        guard let cid = p.id("cid"), cid > 0 else {
            throw BiliNativeError.transport("cid is required")
        }
        let segment = p.int("segment_index", default: 1)
        let danmakuType = p.int("type", default: 1)
        let credential = try await grpcCredential(p)
        let res = try await BiliGRPCClient.shared.call(
            path: BiliGRPCDanmaku.dmSegMobilePath,
            payload: BiliGRPCDanmaku.encodeDmSegMobileReq(
                cid: cid,
                segmentIndex: segment,
                danmakuType: danmakuType
            ),
            credential: credential
        )
        return .object([
            "status": .integer(Int64(res.status)),
            "grpc_status": .integer(Int64(res.grpcStatus)),
            "grpc_message": .string(res.grpcMessage),
            "message_base64": .string(res.message.base64EncodedString()),
        ])
    }

    /// Resolves the account reference the way `service.credential(accountRef(p))`
    /// does. Account-specific lookups beyond the active account need the Go
    /// core's state store, so they fall back.
    private func grpcCredential(_ p: BiliParams) async throws -> BiliCredential {
        let ref = p.string("account").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch ref {
        case "", "active":
            return await credentials.active()
        case "anon", "anonymous", "guest":
            return BiliCredential(
                loggedIn: false,
                mid: 0,
                name: "",
                accessKey: "",
                cookies: await credentials.anonymousCookies() ?? [:]
            )
        default:
            let active = await credentials.active()
            if let mid = Int64(ref), mid > 0, active.mid == mid {
                return active
            }
            throw BiliNativeError.needsEmbeddedCore("gRPC 请求需要账号 \(ref)")
        }
    }
}
