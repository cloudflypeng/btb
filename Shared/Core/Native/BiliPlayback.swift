import Foundation

/// The native playback metadata path.
///
/// The Go core answers `player.resolve` by walking three upstream calls
/// (video info, play URL, player info) and assembling the answer. The same
/// walk runs here on the device, so opening a video no longer waits for a
/// JSON-RPC round trip through the embedded framework. The media itself
/// still streams through the Go core's gateway.
extension BiliNativeService {
    /// The quality labels the Go core uses.
    static let qualityLabels: [Int64: String] = [
        127: "8K",
        126: "杜比视界",
        125: "HDR",
        120: "4K",
        116: "1080P60",
        112: "1080P+",
        80: "1080P",
        74: "720P60",
        64: "720P",
        32: "480P",
        16: "360P",
        6: "240P",
    ]

    /// Resolves the video metadata, the qualities, the audio tracks, the
    /// subtitles and the resume point.
    func resolvePlayer(_ p: BiliParams) async throws -> JSONValue {
        let bvid = p.string("bvid")
        let aid = p.id("aid") ?? 0
        guard !bvid.isEmpty || aid > 0 else {
            throw BiliNativeError.transport("bvid or aid is required")
        }

        var identity: [String: [String]] = [:]
        if !bvid.isEmpty {
            identity["bvid"] = [bvid]
        }
        if aid > 0 {
            identity["aid"] = [String(aid)]
        }
        let info = try await endpoint("videoIntro", p, query: identity)
        guard BiliNativeService.code(info) == 0,
              case .object(let root) = info,
              case .object(let data)? = root["data"] else {
            throw BiliNativeError.transport("视频信息获取失败")
        }

        let resolvedBVID = data["bvid"]?.stringValue ?? bvid
        let resolvedAID = BiliNativeService.number(data["aid"]) ?? aid
        let title = data["title"]?.stringValue ?? ""
        var durationMS = (BiliNativeService.number(data["duration"]) ?? 0) * 1000
        let pages = BiliNativeService.parsePages(data["pages"])

        let pageNo = max(1, Int(p.int("page", default: 1)))
        var page: [String: JSONValue]?
        if pageNo <= pages.count {
            page = pages[pageNo - 1]
        }
        var cid = p.id("cid") ?? 0
        if cid <= 0, let page {
            cid = BiliNativeService.number(page["cid"]) ?? 0
        }
        guard cid > 0 else {
            // The Go core resolves the cid through its stream gateway: let
            // the embedded core do that.
            throw BiliNativeError.needsEmbeddedCore("无法确定分 P id")
        }
        if let page,
           let pageDuration = BiliNativeService.number(page["duration_ms"]), pageDuration > 0 {
            durationMS = pageDuration
        }

        // The play URL: the qualities and the audio tracks.
        var playQuery: [String: [String]] = [
            "cid": [String(cid)],
            "qn": [String(p.int("qn", default: 127))],
            "fnval": ["4048"],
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
        if !resolvedBVID.isEmpty {
            playQuery["bvid"] = [resolvedBVID]
        }
        if resolvedAID > 0 {
            playQuery["avid"] = [String(resolvedAID)]
        }
        if let seasonID = p.id("season_id"), seasonID > 0 {
            playQuery["season_id"] = [String(seasonID)]
        }
        if let epID = p.id("ep_id"), epID > 0 {
            playQuery["ep_id"] = [String(epID)]
        }
        let language = p.string("language")
        if !language.isEmpty {
            playQuery["cur_language"] = [language]
        }
        let play = try await endpoint("ugcUrl", p, query: playQuery)
        guard BiliNativeService.code(play) == 0 else {
            throw BiliNativeError.transport("播放地址获取失败")
        }

        var qualities: [[String: JSONValue]] = []
        var audios: [[String: JSONValue]] = []
        if case .object(let playRoot) = play,
           case .object(let playData)? = playRoot["data"],
           case .object(let dash)? = playData["dash"] {
            if case .array(let videos)? = dash["video"] {
                for stream in videos {
                    guard case .object(let item) = stream else { continue }
                    let qn = BiliNativeService.number(item["id"]) ?? 0
                    let codecID = BiliNativeService.number(item["codecid"]) ?? 0
                    qualities.append([
                        "qn": .integer(qn),
                        "label": .string(BiliNativeService.qualityLabel(qn)),
                        "codecid": .integer(codecID),
                        "codec": .string(BiliNativeService.codecLabel(codecID)),
                        "codecs": item["codecs"] ?? .string(""),
                        "width": .integer(BiliNativeService.number(item["width"]) ?? 0),
                        "height": .integer(BiliNativeService.number(item["height"]) ?? 0),
                        "bandwidth": .integer(BiliNativeService.number(item["bandwidth"]) ?? 0),
                        "frame_rate": item["frameRate"] ?? .string(""),
                        "mime_type": item["mimeType"] ?? .string(""),
                    ])
                }
            }
            if case .array(let audioStreams)? = dash["audio"] {
                for stream in audioStreams {
                    guard case .object(let item) = stream else { continue }
                    audios.append([
                        "id": .integer(BiliNativeService.number(item["id"]) ?? 0),
                        "codecs": item["codecs"] ?? .string(""),
                        "bandwidth": .integer(BiliNativeService.number(item["bandwidth"]) ?? 0),
                    ])
                }
            }
        }
        qualities.sort { left, right in
            let leftQN = BiliNativeService.number(left["qn"]) ?? 0
            let rightQN = BiliNativeService.number(right["qn"]) ?? 0
            if leftQN == rightQN {
                return BiliNativeService.codecRank(left["codec"]?.stringValue ?? "")
                    < BiliNativeService.codecRank(right["codec"]?.stringValue ?? "")
            }
            return leftQN > rightQN
        }
        audios.sort { left, right in
            (BiliNativeService.number(left["bandwidth"]) ?? 0)
                > (BiliNativeService.number(right["bandwidth"]) ?? 0)
        }

        // The player info: the subtitles and the resume point.
        var infoQuery: [String: [String]] = [:]
        if !resolvedBVID.isEmpty {
            infoQuery["bvid"] = [resolvedBVID]
        }
        if resolvedAID > 0 {
            infoQuery["aid"] = [String(resolvedAID)]
        }
        infoQuery["cid"] = [String(cid)]
        if let seasonID = p.id("season_id"), seasonID > 0 {
            infoQuery["season_id"] = [String(seasonID)]
        }
        if let epID = p.id("ep_id"), epID > 0 {
            infoQuery["ep_id"] = [String(epID)]
        }
        var playInfo: [String: JSONValue] = [:]
        if let result = try? await endpoint("playInfo", p, query: infoQuery),
           BiliNativeService.code(result) == 0,
           case .object(let root) = result,
           case .object(let payload)? = root["data"] {
            playInfo = payload
        }

        let subtitles = BiliNativeService.parseSubtitles(playInfo)
        let lastPlayCID = BiliNativeService.number(playInfo["last_play_cid"]) ?? 0
        let lastPlayMS = BiliNativeService.number(playInfo["last_play_time"]) ?? 0
        let resumeMS = lastPlayCID == cid ? lastPlayMS : 0

        let requestedQN = p.int("qn", default: 80)
        var defaultQN: Int64 = 0
        for quality in qualities {
            let qn = BiliNativeService.number(quality["qn"]) ?? 0
            if qn <= requestedQN, qn > defaultQN {
                defaultQN = qn
            }
        }
        if defaultQN == 0, let first = qualities.first {
            defaultQN = BiliNativeService.number(first["qn"]) ?? 0
        }

        var output: [String: JSONValue] = [
            "bvid": .string(resolvedBVID),
            "aid": .integer(resolvedAID),
            "cid": .integer(cid),
            "page": .integer(Int64(pageNo)),
            "title": .string(title),
            "duration_ms": .integer(durationMS),
            "pages": .array(pages.map { .object($0) }),
            "qualities": .array(qualities.map { .object($0) }),
            "audio": .array(audios.map { .object($0) }),
            "subtitles": .array(subtitles.map { .object($0) }),
            "resume_ms": .integer(resumeMS),
            "last_play_cid": .integer(lastPlayCID),
            "default_qn": .integer(defaultQN),
            "default_codec": .string(p.string("codec", default: "hevc")),
            "playable": .bool(!qualities.isEmpty),
            "is_preview": .bool(BiliNativeService.bool(data["is_ugc_pay_preview"])),
        ]
        if let page {
            output["page_title"] = page["part"] ?? .string("")
        }
        if let permission = playInfo["permission"] {
            output["permission"] = permission
        }
        return .object(output)
    }

    /// Reports the playback position to Bilibili.
    func reportProgress(_ p: BiliParams) async throws -> JSONValue {
        let bvid = p.string("bvid")
        let aid = p.id("aid") ?? 0
        let cid = p.id("cid") ?? 0
        guard cid > 0, !bvid.isEmpty || aid > 0 else {
            throw BiliNativeError.transport("cid and bvid/aid are required")
        }
        var progressMS = p.id("progress_ms") ?? (p.int("progress", default: 0) * 1000)
        if progressMS < 0 {
            progressMS = -1
        }
        let credential = await credentials.active()
        guard credential.loggedIn else {
            return .object([
                "reported": .bool(false),
                "reason": .string("auth_required"),
            ])
        }
        var form: [String: [String]] = [:]
        if !bvid.isEmpty {
            form["bvid"] = [bvid]
        } else {
            form["aid"] = [String(aid)]
        }
        form["cid"] = [String(cid)]
        var playedTime = progressMS / 1000
        if progressMS < 0 || p.string("event") == "end" {
            playedTime = -1
        }
        form["played_time"] = [String(playedTime)]
        form["type"] = ["3"]
        form["sub_type"] = ["0"]
        let result = try await endpoint("heartBeat", p, method: "POST", form: form)
        return .object([
            "reported": .bool(BiliNativeService.code(result) == 0),
            "code": .integer(BiliNativeService.code(result)),
            "message": result.objectValue?["message"] ?? .string(""),
        ])
    }

    // MARK: - Helpers

    /// The pages of a video, the way the Go core renders them.
    static func parsePages(_ value: JSONValue?) -> [[String: JSONValue]] {
        guard case .array(let items)? = value else { return [] }
        var pages: [[String: JSONValue]] = []
        for item in items {
            guard case .object(let page) = item else { continue }
            pages.append([
                "page": .integer(number(page["page"]) ?? 0),
                "cid": .integer(number(page["cid"]) ?? 0),
                "part": page["part"] ?? .string(""),
                "duration_ms": .integer((number(page["duration"]) ?? 0) * 1000),
            ])
        }
        return pages
    }

    /// The subtitles of a player info answer.
    static func parseSubtitles(_ playInfo: [String: JSONValue]) -> [[String: JSONValue]] {
        guard case .object(let subtitle)? = playInfo["subtitle"],
              case .array(let items)? = subtitle["subtitles"] else {
            return []
        }
        var out: [[String: JSONValue]] = []
        for item in items {
            guard case .object(let sub) = item else { continue }
            guard let raw = sub["subtitle_url"]?.stringValue,
                  let normalized = normalizeSubtitleURL(raw) else {
                continue
            }
            out.append([
                "lan": sub["lan"] ?? .string(""),
                "label": sub["lan_doc"] ?? .string(""),
                "url": .string(normalized),
                "id": sub["id_str"] ?? .string(""),
                "ai_type": .integer(number(sub["ai_type"]) ?? 0),
                "ai_status": .integer(number(sub["ai_status"]) ?? 0),
            ])
        }
        return out
    }

    /// Only Bilibili's own subtitle hosts are allowed.
    static func normalizeSubtitleURL(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            return nil
        }
        if value.hasPrefix("//") {
            value = "https:" + value
        }
        guard var components = URLComponents(string: value),
              let host = components.host, !host.isEmpty else {
            return nil
        }
        if components.scheme == nil {
            components.scheme = "https"
        }
        guard components.scheme == "https" else { return nil }
        let lowered = host.lowercased()
        for suffix in ["hdslb.com", "bilibili.com", "bilivideo.com"] {
            if lowered == suffix || lowered.hasSuffix("." + suffix) {
                return components.url?.absoluteString
            }
        }
        return nil
    }

    static func qualityLabel(_ qn: Int64) -> String {
        qualityLabels[qn] ?? "QN\(qn)"
    }

    static func codecLabel(_ codecID: Int64) -> String {
        switch codecID {
        case 7:
            return "avc"
        case 12:
            return "hevc"
        case 13:
            return "av1"
        default:
            return "codec\(codecID)"
        }
    }

    static func codecRank(_ codec: String) -> Int {
        switch codec {
        case "hevc":
            return 0
        case "avc":
            return 1
        case "av1":
            return 2
        default:
            return 3
        }
    }

    /// A number in any of the shapes the upstream answers use.
    static func number(_ value: JSONValue?) -> Int64? {
        guard let value else { return nil }
        switch value {
        case .integer(let number):
            return number
        case .number(let number):
            return Int64(number)
        case .string(let text):
            return Int64(text.trimmingCharacters(in: .whitespaces))
        default:
            return nil
        }
    }

    static func bool(_ value: JSONValue?) -> Bool {
        if case .bool(let flag) = value { return flag }
        return false
    }
}
