import Foundation
import Network

// MARK: - Wire constants

/// Upstream headers used by the Go core's stream gateway (`stream_gateway.go`).
/// The Safari User-Agent and the web Referer are both required by bilivideo's
/// range endpoint; swapping in the app UA or dropping the Referer gets 403.
private let biliStreamUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
private let biliStreamReferer = "https://www.bilibili.com/"
private let biliStreamHLSContentType = "application/vnd.apple.mpegurl"
private let biliStreamSessionLifetime: TimeInterval = 2 * 60 * 60

// MARK: - DASH / HLS value types

/// One fMP4 fragment described by an `sidx` reference.
struct BiliHLSegment: Sendable {
    let offset: Int64
    let size: Int64
    let duration: Double
}

/// A DASH stream reduced to its byte ranges and candidate URLs (`streamSource`).
struct BiliStreamSource: Sendable {
    let id: Int
    let codecID: Int
    let codecs: String
    let width: Int
    let height: Int
    let bandwidth: Int64
    let frameRate: Double
    let mimeType: String
    let urls: [String]
    let initStart: Int64
    let initEnd: Int64
    let indexStart: Int64
    let indexEnd: Int64
}

/// One prepared track: init segment plus the `sidx`-derived fragments.
struct BiliStreamTrack: Sendable {
    let source: BiliStreamSource
    let initData: Data
    let segments: [BiliHLSegment]
}

/// A live gateway session. A value type so lookups can release the actor while
/// an upstream proxy request is in flight.
struct BiliStreamSession: Sendable {
    let id: String
    let video: BiliStreamTrack
    let audio: BiliStreamTrack?
    let videoSegments: [BiliHLSegment]
    let audioSegments: [BiliHLSegment]
    let masterPlaylist: String
    let videoPlaylist: String
    let audioPlaylist: String
    var expiresAt: Date
}

// MARK: - playurl response decoding

/// The Go `playURLPayload` / `dashStream` / `segmentBase` wire shapes.
struct BiliPlayURLPayload: Decodable {
    let code: Int
    let message: String
    let data: BiliPlayURLData?
}

struct BiliPlayURLData: Decodable {
    let timelength: Int64
    let dash: BiliDashPayload?

    enum CodingKeys: String, CodingKey {
        case timelength, dash
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Go decodes a missing `timelength` as 0.
        timelength = try container.decodeIfPresent(Int64.self, forKey: .timelength) ?? 0
        dash = try container.decodeIfPresent(BiliDashPayload.self, forKey: .dash)
    }
}

struct BiliDashPayload: Decodable {
    let video: [BiliDashStream]?
    let audio: [BiliDashStream]?
}

struct BiliDashSegmentBase: Decodable {
    let initialization: String
    let indexRange: String
    let indexRangeCamel: String

    enum CodingKeys: String, CodingKey {
        case initialization
        case indexRange = "index_range"
        case indexRangeCamel = "indexRange"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        initialization = try c.decodeIfPresent(String.self, forKey: .initialization) ?? ""
        indexRange = try c.decodeIfPresent(String.self, forKey: .indexRange) ?? ""
        indexRangeCamel = try c.decodeIfPresent(String.self, forKey: .indexRangeCamel) ?? ""
    }

    init(initialization: String = "", indexRange: String = "", indexRangeCamel: String = "") {
        self.initialization = initialization
        self.indexRange = indexRange
        self.indexRangeCamel = indexRangeCamel
    }
}

struct BiliDashStream: Decodable {
    let id: Int
    let codecID: Int
    let codecs: String
    let width: Int
    let height: Int
    let frameRate: String
    let bandwidth: Int64
    let mimeType: String
    let baseURL: String
    let baseURLOld: String
    let backupURL: [String]
    let backupURLOld: [String]
    let segmentBase: BiliDashSegmentBase
    let segmentBaseCamel: BiliDashSegmentBase

    enum CodingKeys: String, CodingKey {
        case id, codecs, width, height, bandwidth
        case codecID = "codecid"
        case frameRate = "frameRate"
        case mimeType = "mimeType"
        case baseURL = "baseUrl"
        case baseURLOld = "base_url"
        case backupURL = "backupUrl"
        case backupURLOld = "backup_url"
        case segmentBase = "segment_base"
        case segmentBaseCamel = "SegmentBase"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id) ?? 0
        codecID = try c.decodeIfPresent(Int.self, forKey: .codecID) ?? 0
        codecs = try c.decodeIfPresent(String.self, forKey: .codecs) ?? ""
        width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
        height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
        frameRate = try c.decodeIfPresent(String.self, forKey: .frameRate) ?? ""
        bandwidth = try c.decodeIfPresent(Int64.self, forKey: .bandwidth) ?? 0
        mimeType = try c.decodeIfPresent(String.self, forKey: .mimeType) ?? ""
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        baseURLOld = try c.decodeIfPresent(String.self, forKey: .baseURLOld) ?? ""
        backupURL = try c.decodeIfPresent([String].self, forKey: .backupURL) ?? []
        backupURLOld = try c.decodeIfPresent([String].self, forKey: .backupURLOld) ?? []
        segmentBase = try c.decodeIfPresent(BiliDashSegmentBase.self, forKey: .segmentBase) ?? BiliDashSegmentBase()
        segmentBaseCamel = try c.decodeIfPresent(BiliDashSegmentBase.self, forKey: .segmentBaseCamel) ?? BiliDashSegmentBase()
    }
}

// MARK: - DASH stream selection (mirror of stream.go)

private func biliStreamURLs(_ stream: BiliDashStream) -> [String] {
    var primary = stream.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    if primary.isEmpty {
        primary = stream.baseURLOld.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let backups = stream.backupURL.isEmpty ? stream.backupURLOld : stream.backupURL
    var urls: [String] = []
    if !primary.isEmpty { urls.append(primary) }
    for raw in backups {
        let backup = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !backup.isEmpty && !urls.contains(backup) {
            urls.append(backup)
        }
    }
    return urls
}

private func biliParseByteRange(_ raw: String) -> (start: Int64, end: Int64)? {
    let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 2,
          let start = Int64(parts[0].trimmingCharacters(in: .whitespaces)),
          let end = Int64(parts[1].trimmingCharacters(in: .whitespaces)),
          start >= 0, end >= start else {
        return nil
    }
    return (start, end)
}

private func biliStreamRanges(_ stream: BiliDashStream) -> (Int64, Int64, Int64, Int64)? {
    var base = stream.segmentBase
    if base.initialization.isEmpty && base.indexRange.isEmpty {
        base = stream.segmentBaseCamel
    }
    guard let initRange = biliParseByteRange(base.initialization) else { return nil }
    let indexRaw = base.indexRange.isEmpty ? base.indexRangeCamel : base.indexRange
    guard let indexRange = biliParseByteRange(indexRaw) else { return nil }
    return (initRange.start, initRange.end, indexRange.start, indexRange.end)
}

private func biliToStreamSource(_ stream: BiliDashStream) -> BiliStreamSource? {
    let urls = biliStreamURLs(stream)
    guard let ranges = biliStreamRanges(stream) else { return nil }
    let frameRate = Double(String(stream.frameRate.trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "")) ?? 0
    var mimeType = stream.mimeType
    if mimeType.isEmpty {
        mimeType = stream.width > 0 ? "video/mp4" : "audio/mp4"
    }
    return BiliStreamSource(
        id: stream.id,
        codecID: stream.codecID,
        codecs: stream.codecs,
        width: stream.width,
        height: stream.height,
        bandwidth: stream.bandwidth,
        frameRate: frameRate,
        mimeType: mimeType,
        urls: urls,
        initStart: ranges.0,
        initEnd: ranges.1,
        indexStart: ranges.2,
        indexEnd: ranges.3
    )
}

private func biliIsAACStream(_ stream: BiliDashStream) -> Bool {
    let codecs = stream.codecs.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if codecs.hasPrefix("mp4a.") { return true }
    switch stream.id {
    case 30216, 30232, 30280:
        return true
    default:
        return false
    }
}

func biliChooseVideoStream(_ streams: [BiliDashStream], qn: Int64, codec rawCodec: String) -> BiliStreamSource? {
    let codec = rawCodec.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().isEmpty
        ? "hevc"
        : rawCodec.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard codec == "hevc" || codec == "avc" else { return nil }

    let avail = streams.filter { stream in
        guard stream.id > 0, !biliStreamURLs(stream).isEmpty, biliStreamRanges(stream) != nil else {
            return false
        }
        return true
    }
    guard !avail.isEmpty else { return nil }

    var target: Int64 = 0
    for stream in avail {
        let id = Int64(stream.id)
        if id <= qn && id > target { target = id }
    }
    if target == 0 {
        for stream in avail {
            let id = Int64(stream.id)
            if id > target { target = id }
        }
    }

    let preferredCID = codec == "avc" ? 7 : 12
    var chosen: BiliDashStream?
    for stream in avail {
        guard Int64(stream.id) == target else { continue }
        if stream.codecID == preferredCID {
            chosen = stream
            break
        }
        if chosen == nil && stream.codecID != 13 {
            chosen = stream
        }
    }
    guard let chosen else { return nil }
    return biliToStreamSource(chosen)
}

func biliChooseAudioStream(_ streams: [BiliDashStream], audioID: Int64) -> BiliStreamSource? {
    var chosen: BiliDashStream?
    for stream in streams {
        guard !biliStreamURLs(stream).isEmpty, biliStreamRanges(stream) != nil else { continue }
        if audioID > 0 {
            if Int64(stream.id) == audioID {
                chosen = stream
                break
            }
            continue
        }
        guard let current = chosen else {
            chosen = stream
            continue
        }
        let chosenAAC = biliIsAACStream(current)
        let streamAAC = biliIsAACStream(stream)
        if streamAAC != chosenAAC {
            if streamAAC { chosen = stream }
            continue
        }
        if stream.bandwidth > current.bandwidth {
            chosen = stream
        }
    }
    guard let chosen else { return nil }
    return biliToStreamSource(chosen)
}

// MARK: - SIDX parsing (mirror of parseSIDX / parseSIDXBox)

private func biliBE16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
    (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
}

private func biliBE32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    (UInt32(bytes[offset]) << 24) | (UInt32(bytes[offset + 1]) << 16)
        | (UInt32(bytes[offset + 2]) << 8) | UInt32(bytes[offset + 3])
}

private func biliBE64(_ bytes: [UInt8], _ offset: Int) -> UInt64 {
    (UInt64(biliBE32(bytes, offset)) << 32) | UInt64(biliBE32(bytes, offset + 4))
}

func biliParseSIDX(_ data: Data, indexStart: Int64) throws -> [BiliHLSegment] {
    let bytes = [UInt8](data)
    var offset = 0
    while offset + 8 <= bytes.count {
        let size32 = biliBE32(bytes, offset)
        let boxType = String(bytes: bytes[offset + 4 ..< offset + 8], encoding: .ascii) ?? ""
        var size = Int64(size32)
        var header: Int64 = 8
        if size == 1 {
            guard offset + 16 <= bytes.count else {
                throw BiliNativeError.transport("truncated extended box header")
            }
            let extended = biliBE64(bytes, offset + 8)
            guard extended <= UInt64(Int64.max) else {
                throw BiliNativeError.transport("invalid box size \(extended) at offset \(offset)")
            }
            size = Int64(extended)
            header = 16
        } else if size == 0 {
            size = Int64(bytes.count - offset)
        }
        guard size >= header, Int64(offset) + size <= Int64(bytes.count) else {
            throw BiliNativeError.transport("invalid box size \(size) at offset \(offset)")
        }
        if boxType == "sidx" {
            let box = Array(bytes[offset ..< offset + Int(size)])
            return try biliParseSIDXBox(box, header: Int(header), boxStart: indexStart + Int64(offset), boxSize: size)
        }
        offset += Int(size)
    }
    throw BiliNativeError.transport("sidx box not found")
}

private func biliParseSIDXBox(
    _ box: [UInt8],
    header: Int,
    boxStart: Int64,
    boxSize: Int64
) throws -> [BiliHLSegment] {
    let payload = Array(box[header...])
    guard payload.count >= 12 else {
        throw BiliNativeError.transport("sidx payload too short")
    }
    let version = payload[0]
    var position = 4
    guard payload.count >= position + 8 else {
        throw BiliNativeError.transport("sidx timescale missing")
    }
    let timescale = biliBE32(payload, position + 4)
    position += 8

    var firstOffset: UInt64 = 0
    if version == 0 {
        guard payload.count >= position + 8 else {
            throw BiliNativeError.transport("sidx version 0 fields missing")
        }
        firstOffset = UInt64(biliBE32(payload, position + 4))
        position += 8
    } else if version == 1 {
        guard payload.count >= position + 16 else {
            throw BiliNativeError.transport("sidx version 1 fields missing")
        }
        firstOffset = biliBE64(payload, position + 8)
        position += 16
    } else {
        throw BiliNativeError.transport("unsupported sidx version \(version)")
    }
    guard timescale != 0 else {
        throw BiliNativeError.transport("sidx timescale is zero")
    }

    guard payload.count >= position + 4 else {
        throw BiliNativeError.transport("sidx reference count missing")
    }
    position += 2 // reserved
    let referenceCount = Int(biliBE16(payload, position))
    position += 2
    guard referenceCount > 0 else {
        throw BiliNativeError.transport("sidx has no references")
    }
    guard payload.count >= position + referenceCount * 12 else {
        throw BiliNativeError.transport("sidx references truncated")
    }

    guard firstOffset <= UInt64(Int64.max) else {
        throw BiliNativeError.transport("sidx first offset overflow")
    }
    var offset = boxStart + boxSize + Int64(firstOffset)
    var segments: [BiliHLSegment] = []
    segments.reserveCapacity(referenceCount)
    for i in 0..<referenceCount {
        let word = biliBE32(payload, position)
        position += 4
        guard word >> 31 == 0 else {
            throw BiliNativeError.transport("hierarchical sidx references are not supported")
        }
        let size = Int64(word & 0x7fffffff)
        let duration = biliBE32(payload, position)
        position += 8 // duration and SAP word
        guard size > 0 else {
            throw BiliNativeError.transport("sidx reference \(i) has zero size")
        }
        segments.append(BiliHLSegment(
            offset: offset,
            size: size,
            duration: Double(duration) / Double(timescale)
        ))
        offset += size
    }
    return segments
}

// MARK: - Playlist builders (mirror of mediaPlaylist / masterPlaylist)

private func biliSprintf(_ format: String, _ args: CVarArg...) -> String {
    String(format: format, locale: Locale(identifier: "en_US_POSIX"), arguments: args)
}

func biliMediaPlaylist(
    _ segments: [BiliHLSegment],
    mediaName: String,
    initName: String
) throws -> String {
    guard !segments.isEmpty else {
        throw BiliNativeError.transport("no HLS segments")
    }
    var maxDuration = 0.0
    for segment in segments {
        guard segment.size > 0, segment.duration > 0 else {
            throw BiliNativeError.transport("invalid HLS segment")
        }
        if segment.duration > maxDuration { maxDuration = segment.duration }
    }
    var targetDuration = Int(ceil(maxDuration))
    if targetDuration < 1 { targetDuration = 1 }

    var text = ""
    text += "#EXTM3U\n"
    text += "#EXT-X-VERSION:7\n"
    text += "#EXT-X-PLAYLIST-TYPE:VOD\n"
    text += "#EXT-X-INDEPENDENT-SEGMENTS\n"
    text += "#EXT-X-TARGETDURATION:\(targetDuration)\n"
    text += "#EXT-X-MEDIA-SEQUENCE:0\n"
    text += biliSprintf("#EXT-X-MAP:URI=\"%@\"\n", initName)
    for segment in segments {
        text += biliSprintf("#EXTINF:%.6f,\n", segment.duration)
        text += "#EXT-X-BYTERANGE:\(segment.size)@\(segment.offset)\n"
        text += mediaName + "\n"
    }
    text += "#EXT-X-ENDLIST\n"
    return text
}

private func biliTrackBitrates(_ track: BiliStreamTrack?) -> (peak: Int64, average: Int64) {
    guard let track else { return (0, 0) }
    var totalBytes: Int64 = 0
    var totalDuration = 0.0
    var peak: Int64 = 0
    for segment in track.segments {
        guard segment.size > 0, segment.duration > 0 else { continue }
        totalBytes += segment.size
        totalDuration += segment.duration
        let rate = Int64(Double(segment.size) * 8 / segment.duration)
        if rate > peak { peak = rate }
    }
    let average = totalDuration > 0 ? Int64(Double(totalBytes) * 8 / totalDuration) : 0
    return (peak, average)
}

func biliMasterPlaylist(_ video: BiliStreamTrack, audio: BiliStreamTrack?) -> String {
    var text = ""
    text += "#EXTM3U\n"
    text += "#EXT-X-VERSION:7\n"
    text += "#EXT-X-INDEPENDENT-SEGMENTS\n"
    if audio != nil {
        text += "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"audio\",NAME=\"audio\",DEFAULT=YES,AUTOSELECT=YES,URI=\"audio.m3u8\"\n"
    }

    let videoRates = biliTrackBitrates(video)
    let audioRates = biliTrackBitrates(audio)
    var bandwidth = videoRates.peak + audioRates.peak
    var average = videoRates.average + audioRates.average
    if bandwidth > 0 {
        // EXT-X-STREAM-INF BANDWIDTH is the peak segment bit rate; upstream
        // playurl reports only the average, which AVPlayer rejects with
        // -12318 and can leave playback waiting to minimize stalls.
        bandwidth = bandwidth * 105 / 100
    } else {
        bandwidth = video.source.bandwidth + (audio?.source.bandwidth ?? 0)
        average = bandwidth
    }
    if average <= 0 || average > bandwidth { average = bandwidth }

    var codecs = video.source.codecs
    if let audio {
        let audioCodecs = audio.source.codecs.isEmpty ? "mp4a.40.2" : audio.source.codecs
        codecs = codecs.isEmpty ? audioCodecs : codecs + "," + audioCodecs
    }
    if bandwidth <= 0 { bandwidth = 1 }

    text += "#EXT-X-STREAM-INF:BANDWIDTH=\(bandwidth),AVERAGE-BANDWIDTH=\(average)"
    if video.source.width > 0 && video.source.height > 0 {
        text += ",RESOLUTION=\(video.source.width)x\(video.source.height)"
    }
    if video.source.frameRate > 0 {
        text += biliSprintf(",FRAME-RATE=%.3f", video.source.frameRate)
    }
    if !codecs.isEmpty {
        text += biliSprintf(",CODECS=\"%@\"", codecs)
    }
    if audio != nil {
        text += ",AUDIO=\"audio\""
    }
    text += "\nvideo.m3u8\n"
    return text
}

// MARK: - Upstream HTTP client

/// A `URLSession` dedicated to bilivideo range requests. `URLSession` is
/// `@unchecked Sendable` on Darwin, so the box keeps the shared client simple.
final class BiliStreamUpstream: @unchecked Sendable {
    /// One shared client for the range requests of streams and downloads.
    static let shared = BiliStreamUpstream()

    let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 8
        configuration.httpShouldUsePipelining = false
        session = URLSession(configuration: configuration)
    }

    /// `setUpstreamHeaders` from `stream_gateway.go`.
    static func applyHeaders(to request: inout URLRequest) {
        request.setValue(biliStreamUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(biliStreamReferer, forHTTPHeaderField: "Referer")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    }

    /// `fetchRange` from `stream_gateway.go`: walks the candidate URLs, asks
    /// for `bytes=start-end`, accepts 206 or 200 (only when start == 0) and
    /// requires at least `end - start + 1` bytes.
    func fetchRange(urls: [String], start: Int64, end: Int64) async throws -> Data {
        guard start >= 0, end >= start else {
            throw BiliNativeError.transport("invalid byte range \(start)-\(end)")
        }
        let expected = Int(end - start + 1)
        var lastError: Error?
        for rawURL in urls {
            guard let url = URL(string: rawURL) else {
                lastError = BiliNativeError.transport("invalid upstream URL")
                continue
            }
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            Self.applyHeaders(to: &request)
            request.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    lastError = BiliNativeError.transport("invalid upstream response")
                    continue
                }
                let accepted = http.statusCode == 206 || (http.statusCode == 200 && start == 0)
                guard accepted else {
                    lastError = BiliNativeError.transport("upstream \(Self.hostOf(rawURL)) returned \(http.statusCode)")
                    continue
                }
                guard data.count >= expected else {
                    lastError = BiliNativeError.transport("short range response: got \(data.count) bytes, want \(expected)")
                    continue
                }
                return data.prefix(expected)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? BiliNativeError.transport("no upstream URL")
    }

    /// `validateSegment` from `stream_gateway.go`: the fragment must start
    /// with an ISO BMFF `moof` or `styp` box.
    func validateSegment(urls: [String], segment: BiliHLSegment) async throws {
        let data = try await fetchRange(urls: urls, start: segment.offset, end: segment.offset + 11)
        guard data.count >= 8 else {
            throw BiliNativeError.transport("segment header too short")
        }
        let boxType = String(decoding: data.dropFirst(4).prefix(4), as: UTF8.self)
        guard boxType == "moof" || boxType == "styp" else {
            throw BiliNativeError.transport("segment starts with \"\(boxType)\", expected moof/styp")
        }
    }

    private static func hostOf(_ rawURL: String) -> String {
        guard let scheme = rawURL.range(of: "://") else { return rawURL }
        let rest = rawURL[scheme.upperBound...]
        if let slash = rest.firstIndex(of: "/") {
            return String(rest[..<slash])
        }
        return String(rest)
    }
}

// MARK: - Minimal HTTP/1.1 over Network.framework

private struct BiliHTTPRequest: Sendable {
    let method: String
    let path: String
    let query: String
    let headers: [String: String]
}

private struct BiliHTTPResponse: Sendable {
    let status: Int
    let reason: String
    let headers: [(String, String)]
    let body: Data
}

/// Settles the listener-ready continuation exactly once, even if the listener
/// fails or is cancelled shortly after becoming ready.
private final class BiliListenerReadyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<NWListener, Error>?

    func setContinuation(_ continuation: CheckedContinuation<NWListener, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func resolve(_ result: Result<NWListener, Error>) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(with: result)
    }
}

/// The loopback HLS gateway (`stream_gateway.go`).
///
/// `NWListener` binds 127.0.0.1 on an ephemeral port and speaks just enough
/// HTTP/1.1 for AVPlayer: GET/HEAD, Range proxying and the exact playlist
/// text the Go gateway produces. Each connection serves one request with
/// `Connection: close` (AVPlayer/URLSession reconnect transparently) and is
/// released as soon as the response is written. Sessions live for two hours
/// and are renewed on every request, matching `g.session(id)`.
actor BiliStreamGateway {
    static let shared = BiliStreamGateway()

    private static let queue = DispatchQueue(label: "com.cloudflypeng.btb.stream.gateway")
    private static let upstream = BiliStreamUpstream()

    private var listener: NWListener?
    private var listenerTask: Task<NWListener, Error>?
    private var baseURL = ""
    private var sessions: [String: BiliStreamSession] = [:]
    private var closed = false

    // MARK: - Lifecycle

    private func ensureStarted() async throws {
        if listener != nil {
            guard !closed else {
                throw BiliNativeError.transport("gateway is closed")
            }
            return
        }
        // Two stream.start calls (prewarm and playback) can race here; share
        // one listener creation so no loopback port is leaked.
        if let pending = listenerTask {
            _ = try await pending.value
            guard listener != nil, !closed else {
                throw BiliNativeError.transport("gateway is closed")
            }
            return
        }
        let task = Task.detached { [weak self] () -> NWListener in
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
                host: NWEndpoint.Host("127.0.0.1"),
                port: NWEndpoint.Port(rawValue: 0)!
            )
            let box = BiliListenerReadyBox()
            let newListener: NWListener
            do {
                newListener = try NWListener(using: parameters)
            } catch {
                throw BiliNativeError.transport("start HLS gateway: \(error.localizedDescription)")
            }
            newListener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    box.resolve(.success(newListener))
                case .failed(let error):
                    box.resolve(.failure(error))
                case .cancelled:
                    box.resolve(.failure(BiliNativeError.transport("HLS gateway cancelled")))
                default:
                    break
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                guard let self else {
                    connection.cancel()
                    return
                }
                self.accept(connection)
            }
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<NWListener, Error>) in
                box.setContinuation(continuation)
                newListener.start(queue: Self.queue)
            }
        }
        listenerTask = task
        do {
            let ready = try await task.value
            listener = ready
            baseURL = "http://127.0.0.1:\(ready.port?.rawValue ?? 0)"
            closed = false
        } catch {
            listenerTask = nil
            throw error
        }
        listenerTask = nil
    }

    /// Releases the loopback port when the last session ends. The next
    /// `stream.start` opens a fresh listener on a new ephemeral port.
    private func shutdownIfIdle() {
        guard sessions.isEmpty else { return }
        listener?.cancel()
        listener = nil
        listenerTask = nil
        baseURL = ""
        closed = true
    }

    // MARK: - Session preparation

    /// `gateway.start` from `stream_gateway.go`.
    func start(video: BiliStreamSource, audio: BiliStreamSource?) async throws -> BiliStreamSession {
        try await ensureStarted()
        let deadline = Date().addingTimeInterval(30)
        let upstream = Self.upstream

        func checkDeadline() throws {
            guard Date() < deadline else {
                throw BiliNativeError.transport("prepare HLS stream: timed out")
            }
        }

        let videoInit: Data
        do {
            videoInit = try await upstream.fetchRange(urls: video.urls, start: video.initStart, end: video.initEnd)
        } catch {
            throw BiliNativeError.transport("fetch video init: \(error.localizedDescription)")
        }
        try checkDeadline()

        let videoIndex: Data
        do {
            videoIndex = try await upstream.fetchRange(urls: video.urls, start: video.indexStart, end: video.indexEnd)
        } catch {
            throw BiliNativeError.transport("fetch video index: \(error.localizedDescription)")
        }
        let videoSegments: [BiliHLSegment]
        do {
            videoSegments = try biliParseSIDX(videoIndex, indexStart: video.indexStart)
        } catch {
            throw BiliNativeError.transport("parse video index: \(error.localizedDescription)")
        }
        guard let firstVideo = videoSegments.first else {
            throw BiliNativeError.transport("parse video index: no segments")
        }
        do {
            try await upstream.validateSegment(urls: video.urls, segment: firstVideo)
        } catch {
            throw BiliNativeError.transport("validate video index: \(error.localizedDescription)")
        }
        let videoTrack = BiliStreamTrack(source: video, initData: videoInit, segments: videoSegments)
        try checkDeadline()

        var audioTrack: BiliStreamTrack?
        var audioSegments: [BiliHLSegment] = []
        if let audio {
            let audioInit: Data
            do {
                audioInit = try await upstream.fetchRange(urls: audio.urls, start: audio.initStart, end: audio.initEnd)
            } catch {
                throw BiliNativeError.transport("fetch audio init: \(error.localizedDescription)")
            }
            try checkDeadline()

            let audioIndex: Data
            do {
                audioIndex = try await upstream.fetchRange(urls: audio.urls, start: audio.indexStart, end: audio.indexEnd)
            } catch {
                throw BiliNativeError.transport("fetch audio index: \(error.localizedDescription)")
            }
            do {
                audioSegments = try biliParseSIDX(audioIndex, indexStart: audio.indexStart)
            } catch {
                throw BiliNativeError.transport("parse audio index: \(error.localizedDescription)")
            }
            guard let firstAudio = audioSegments.first else {
                throw BiliNativeError.transport("parse audio index: no segments")
            }
            do {
                try await upstream.validateSegment(urls: audio.urls, segment: firstAudio)
            } catch {
                throw BiliNativeError.transport("validate audio index: \(error.localizedDescription)")
            }
            audioTrack = BiliStreamTrack(source: audio, initData: audioInit, segments: audioSegments)
        }

        let videoPlaylist = try biliMediaPlaylist(videoSegments, mediaName: "video.mp4", initName: "video-init.mp4")
        var audioPlaylist = ""
        if audioTrack != nil {
            audioPlaylist = try biliMediaPlaylist(audioSegments, mediaName: "audio.mp4", initName: "audio-init.mp4")
        }
        let master = biliMasterPlaylist(videoTrack, audio: audioTrack)

        guard listener != nil, !closed else {
            throw BiliNativeError.transport("gateway is closed")
        }
        let id = Self.sessionID()
        let now = Date()
        for key in sessions.keys where now > sessions[key]!.expiresAt {
            sessions.removeValue(forKey: key)
        }
        let session = BiliStreamSession(
            id: id,
            video: videoTrack,
            audio: audioTrack,
            videoSegments: videoSegments,
            audioSegments: audioSegments,
            masterPlaylist: master,
            videoPlaylist: videoPlaylist,
            audioPlaylist: audioPlaylist,
            expiresAt: now.addingTimeInterval(biliStreamSessionLifetime)
        )
        sessions[id] = session
        return session
    }

    func masterURL(for session: BiliStreamSession) -> String {
        baseURL + "/s/" + session.id + "/master.m3u8"
    }

    /// `gateway.stop` / `gateway.session` from `stream_gateway.go`.
    func stop(_ id: String) -> Bool {
        guard sessions.removeValue(forKey: id) != nil else { return false }
        shutdownIfIdle()
        return true
    }

    private func sessionSnapshot(_ id: String) -> BiliStreamSession? {
        guard let session = sessions[id] else { return nil }
        let now = Date()
        if now > session.expiresAt {
            sessions.removeValue(forKey: id)
            return nil
        }
        var renewed = session
        renewed.expiresAt = now.addingTimeInterval(biliStreamSessionLifetime)
        sessions[id] = renewed
        return renewed
    }

    private nonisolated static func sessionID() -> String {
        var bytes = [UInt8]()
        bytes.reserveCapacity(16)
        for _ in 0..<16 { bytes.append(UInt8.random(in: 0...255)) }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Connection handling

    nonisolated private func accept(_ connection: NWConnection) {
        connection.start(queue: Self.queue)
        Self.readRequest(on: connection, buffer: Data(), gateway: self)
    }

    private nonisolated static func readRequest(
        on connection: NWConnection,
        buffer: Data,
        gateway: BiliStreamGateway
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [gateway] content, _, isComplete, error in
            guard error == nil else {
                connection.cancel()
                return
            }
            var next = buffer
            if let content { next.append(content) }
            let separator = Data("\r\n\r\n".utf8)
            guard let range = next.range(of: separator) else {
                if next.count > 64 * 1024 || isComplete {
                    connection.cancel()
                } else {
                    readRequest(on: connection, buffer: next, gateway: gateway)
                }
                return
            }
            guard let head = String(data: next[next.startIndex..<range.lowerBound], encoding: .utf8) else {
                connection.cancel()
                return
            }
            let request = parseRequest(head)
            Task { [weak gateway] in
                guard let gateway else {
                    connection.cancel()
                    return
                }
                let response = await gateway.handle(request)
                await Self.write(response, on: connection)
            }
        }
    }

    private func handle(_ request: BiliHTTPRequest) async -> BiliHTTPResponse {
        let headOnly = request.method == "HEAD"
        guard request.method == "GET" || request.method == "HEAD" else {
            return Self.errorResponse(status: 405, message: "method not allowed", headOnly: headOnly)
        }
        let parts = request.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "s" || parts[0] == "p" else {
            return Self.notFoundResponse(headOnly: headOnly)
        }
        guard let session = sessionSnapshot(String(parts[1])) else {
            return Self.notFoundResponse(headOnly: headOnly)
        }
        return await Self.respond(String(parts[2]), request: request, session: session)
    }

    private nonisolated static func parseRequest(_ head: String) -> BiliHTTPRequest {
        let lines = head.split(separator: "\r\n", omittingEmptySubsequences: false)
        var method = "GET"
        var target = "/"
        if let first = lines.first {
            let tokens = first.split(separator: " ")
            if tokens.count >= 2 {
                method = String(tokens[0]).uppercased()
                target = String(tokens[1])
            }
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            headers[name] = value
        }
        // Absolute-form request targets are legal in HTTP/1.1; Go's net/http
        // accepts them and routes on the path component.
        if target.contains("://"), let components = URLComponents(string: target) {
            return BiliHTTPRequest(method: method, path: components.path, query: components.query ?? "", headers: headers)
        }
        if let question = target.firstIndex(of: "?") {
            let path = String(target[..<question])
            return BiliHTTPRequest(method: method, path: path.removingPercentEncoding ?? path,
                                   query: String(target[target.index(after: question)...]), headers: headers)
        }
        return BiliHTTPRequest(method: method, path: target.removingPercentEncoding ?? target, query: "", headers: headers)
    }

    private nonisolated static func respond(
        _ resource: String,
        request: BiliHTTPRequest,
        session: BiliStreamSession
    ) async -> BiliHTTPResponse {
        let headOnly = request.method == "HEAD"
        switch resource {
        case "master.m3u8":
            return textResponse(session.masterPlaylist, headOnly: headOnly)
        case "video.m3u8":
            return textResponse(session.videoPlaylist, headOnly: headOnly)
        case "audio.m3u8":
            guard session.audio != nil else { return notFoundResponse(headOnly: headOnly) }
            return textResponse(session.audioPlaylist, headOnly: headOnly)
        case "video-init.mp4":
            return bytesResponse(session.video.initData, contentType: "video/mp4", headOnly: headOnly)
        case "audio-init.mp4":
            guard let audio = session.audio else { return notFoundResponse(headOnly: headOnly) }
            return bytesResponse(audio.initData, contentType: "audio/mp4", headOnly: headOnly)
        case "video.mp4":
            return await proxyTrack(request: request, track: session.video)
        case "audio.mp4":
            guard let audio = session.audio else { return notFoundResponse(headOnly: headOnly) }
            return await proxyTrack(request: request, track: audio)
        default:
            return notFoundResponse(headOnly: headOnly)
        }
    }

    /// `proxyTrack` from `stream_gateway.go`.
    private nonisolated static func proxyTrack(
        request: BiliHTTPRequest,
        track: BiliStreamTrack
    ) async -> BiliHTTPResponse {
        if request.method == "HEAD" {
            return BiliHTTPResponse(status: 200, reason: "OK", headers: [
                ("Content-Type", track.source.mimeType),
                ("Accept-Ranges", "bytes"),
                ("Cache-Control", "no-store"),
                ("Connection", "close"),
            ], body: Data())
        }
        let rangeHeader = request.headers["range"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var lastError = "no upstream URL"
        for rawURL in track.source.urls {
            guard let url = URL(string: rawURL) else {
                lastError = "invalid upstream URL"
                continue
            }
            var urlRequest = URLRequest(url: url)
            urlRequest.httpMethod = "GET"
            BiliStreamUpstream.applyHeaders(to: &urlRequest)
            if !rangeHeader.isEmpty {
                urlRequest.setValue(rangeHeader, forHTTPHeaderField: "Range")
            }
            do {
                let (data, response) = try await upstream.session.data(for: urlRequest)
                guard let http = response as? HTTPURLResponse else {
                    lastError = "invalid upstream response"
                    continue
                }
                let accepted = http.statusCode == 206 || (http.statusCode == 200 && rangeHeader.isEmpty)
                guard accepted else {
                    lastError = "upstream \(http.url?.host ?? rawURL) returned \(http.statusCode)"
                    continue
                }
                var headers = [
                    ("Content-Type", track.source.mimeType),
                    ("Accept-Ranges", "bytes"),
                    ("Cache-Control", "no-store"),
                    ("Connection", "close"),
                ]
                for name in ["Content-Length", "Content-Range", "ETag", "Last-Modified"] {
                    if let value = http.value(forHTTPHeaderField: name), !value.isEmpty {
                        headers.append((name, value))
                    }
                }
                return BiliHTTPResponse(status: http.statusCode, reason: reason(for: http.statusCode), headers: headers, body: data)
            } catch {
                lastError = error.localizedDescription
            }
        }
        return errorResponse(status: 502, message: "upstream range request failed: \(lastError)", headOnly: request.method == "HEAD")
    }

    private nonisolated static func textResponse(_ text: String, headOnly: Bool) -> BiliHTTPResponse {
        let body = Data(text.utf8)
        return BiliHTTPResponse(status: 200, reason: "OK", headers: [
            ("Content-Type", biliStreamHLSContentType),
            ("Cache-Control", "no-store"),
            ("Content-Length", String(body.count)),
            ("Connection", "close"),
        ], body: headOnly ? Data() : body)
    }

    private nonisolated static func bytesResponse(_ data: Data, contentType: String, headOnly: Bool) -> BiliHTTPResponse {
        BiliHTTPResponse(status: 200, reason: "OK", headers: [
            ("Content-Type", contentType),
            ("Cache-Control", "no-store"),
            ("Content-Length", String(data.count)),
            ("Connection", "close"),
        ], body: headOnly ? Data() : data)
    }

    private nonisolated static func notFoundResponse(headOnly: Bool = false) -> BiliHTTPResponse {
        errorResponse(status: 404, message: "404 page not found", headOnly: headOnly)
    }

    private nonisolated static func errorResponse(
        status: Int,
        message: String,
        headOnly: Bool = false
    ) -> BiliHTTPResponse {
        let body = Data((message + "\n").utf8)
        return BiliHTTPResponse(status: status, reason: reason(for: status), headers: [
            ("Content-Type", "text/plain; charset=utf-8"),
            ("X-Content-Type-Options", "nosniff"),
            ("Content-Length", String(body.count)),
            ("Connection", "close"),
        ], body: headOnly ? Data() : body)
    }

    private nonisolated static func reason(for status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 206: return "Partial Content"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 502: return "Bad Gateway"
        default: return "OK"
        }
    }

    /// Serializes one HTTP/1.1 response and sends it in bounded chunks so the
    /// kernel send queue never holds a whole multi-megabyte segment at once.
    private nonisolated static func write(_ response: BiliHTTPResponse, on connection: NWConnection) async {
        var head = "HTTP/1.1 \(response.status) \(response.reason)\r\n"
        for (name, value) in response.headers {
            head += "\(name): \(value)\r\n"
        }
        head += "\r\n"
        var payload = Data(head.utf8)
        payload.append(response.body)

        let chunkSize = 64 * 1024
        var offset = 0
        while offset < payload.count {
            let end = min(offset + chunkSize, payload.count)
            let chunk = payload[offset..<end]
            let sent = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                connection.send(content: chunk, completion: .contentProcessed { error in
                    continuation.resume(returning: error == nil)
                })
            }
            if !sent { break }
            offset = end
        }
        connection.cancel()
    }
}

// MARK: - BiliNativeService RPC handlers

extension BiliNativeService {
    /// `stream.start`: resolves the playurl DASH streams, prepares the local
    /// HLS session and returns the same JSON shape as the Go handler.
    func streamStart(_ p: BiliParams) async throws -> JSONValue {
        let bvid = p.string("bvid").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bvid.isEmpty else {
            throw BiliNativeError.transport("bvid is required")
        }
        let qn = p.int("qn", default: 80)
        let cid: Int64
        if let candidate = p.id("cid"), candidate > 0 {
            cid = candidate
        } else {
            cid = try await resolveStreamCID(bvid: bvid, page: p.int("page", default: 1))
        }
        // The Go core can select a named saved account; the native client only
        // knows the active account from state.json.
        if !p.string("account").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw BiliNativeError.needsEmbeddedCore("stream.start 需要指定账号，交由内嵌核心处理")
        }

        let play = try await endpoint(
            "ugcUrl", p,
            query: BiliNativeService.streamPlayURLQuery(
                bvid: bvid, cid: cid, qn: qn, fnval: p.int("fnval", default: 4048)
            )
        )
        let payload: BiliPlayURLPayload
        do {
            payload = try JSONDecoder().decode(BiliPlayURLPayload.self, from: JSONEncoder().encode(play))
        } catch {
            throw BiliNativeError.transport("decode playurl response: \(error.localizedDescription)")
        }
        guard payload.code == 0 else {
            throw BiliNativeError.transport("playurl: \(payload.message) (code \(payload.code))")
        }
        guard let dash = payload.data?.dash else {
            throw BiliNativeError.transport("playurl returned no DASH streams")
        }

        let codec = p.string("codec", default: "hevc")
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard codec == "hevc" || codec == "avc" else {
            throw BiliNativeError.transport("unsupported codec \"\(codec)\": use hevc or avc")
        }
        guard let video = biliChooseVideoStream(dash.video ?? [], qn: qn, codec: codec) else {
            throw BiliNativeError.transport("no byte-range \(codec) video streams available at quality \(qn)")
        }
        guard let audio = biliChooseAudioStream(dash.audio ?? [], audioID: p.int("audio_id", default: 0)) else {
            throw BiliNativeError.transport("no byte-range audio stream available")
        }

        let gateway = BiliStreamGateway.shared
        let session: BiliStreamSession
        do {
            session = try await gateway.start(video: video, audio: audio)
        } catch {
            throw BiliNativeError.transport("prepare HLS stream: \(error.localizedDescription)")
        }

        var out: [String: JSONValue] = [
            "session_id": .string(session.id),
            "master_url": .string(await gateway.masterURL(for: session)),
            "expires_at": .integer(Int64(session.expiresAt.timeIntervalSince1970)),
            "duration_ms": .integer(payload.data?.timelength ?? 0),
            "video": .object([
                "id": .integer(Int64(video.id)),
                "codecid": .integer(Int64(video.codecID)),
                "codecs": .string(video.codecs),
                "width": .integer(Int64(video.width)),
                "height": .integer(Int64(video.height)),
                "bandwidth": .integer(video.bandwidth),
                "segments": .integer(Int64(session.videoSegments.count)),
            ]),
        ]
        if session.audio != nil {
            out["audio"] = .object([
                "id": .integer(Int64(audio.id)),
                "codecs": .string(audio.codecs),
                "bandwidth": .integer(audio.bandwidth),
                "segments": .integer(Int64(session.audioSegments.count)),
            ])
        }
        return .object(out)
    }

    /// `stream.stop`: drops the session and releases the loopback listener when
    /// no sessions remain.
    func streamStop(_ p: BiliParams) async throws -> JSONValue {
        let sessionID = p.string("session_id").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sessionID.isEmpty else {
            throw BiliNativeError.transport("session_id is required")
        }
        let stopped = await BiliStreamGateway.shared.stop(sessionID)
        return .object(["stopped": .bool(stopped)])
    }

    /// `resolveStreamCID` from `stream.go`.
    private func resolveStreamCID(bvid: String, page: Int64) async throws -> Int64 {
        let result = try await client.call(
            endpoint: "videoIntro",
            method: "GET",
            query: ["bvid": [bvid]]
        )
        let code = BiliNativeService.code(result)
        guard code == 0 else {
            let message = result.objectValue?["message"]?.stringValue ?? ""
            throw BiliNativeError.transport("resolve bvid \(bvid): \(message) (code \(code))")
        }
        guard case .object(let root) = result,
              case .object(let data)? = root["data"] else {
            throw BiliNativeError.transport("resolve bvid \(bvid): no cid in response")
        }
        let pageNo = max(1, Int(page))
        if case .array(let pages)? = data["pages"], pageNo <= pages.count {
            if case .object(let pageMap) = pages[pageNo - 1],
               let cid = BiliNativeService.number(pageMap["cid"]), cid > 0 {
                return cid
            }
        }
        if let cid = BiliNativeService.number(data["cid"]), cid > 0 {
            return cid
        }
        throw BiliNativeError.transport("resolve bvid \(bvid): no cid in response")
    }

    /// The `videoPlayURL` query of `video.go`, limited to the params that
    /// `streamStart` passes into it.
    private static func streamPlayURLQuery(bvid: String, cid: Int64, qn: Int64, fnval: Int64) -> [String: [String]] {
        [
            "bvid": [bvid],
            "cid": [String(cid)],
            "qn": [String(qn)],
            "fnval": [String(fnval)],
            "fourk": ["1"],
            "fnver": ["0"],
            "voice_balance": ["0"],
            "gaia_source": ["pre-load"],
            "isGaiaAvoided": ["true"],
            "web_location": ["1315873"],
            "try_look": ["1"],
            "dm_img_list": ["[]"],
            "dm_img_str": [BiliNativeService.randomBase64(16)],
            "dm_cover_img_str": [BiliNativeService.randomBase64(32)],
            "dm_img_inter": ["{\"ds\":[],\"wh\":[0,0,0],\"of\":[0,0,0]}"],
        ]
    }
}
