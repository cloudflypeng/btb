import Foundation

/// The native write actions: following, commenting, favouriting, watch-later,
/// history and the subtitle helper.
///
/// They are ordinary form posts, so they go straight from the device.
extension BiliNativeService {
    /// Follows or unfollows a user.
    func followUser(_ p: BiliParams) async throws -> JSONValue {
        var fid = p.id("fid") ?? 0
        if fid <= 0 {
            fid = p.id("mid") ?? 0
        }
        guard fid > 0 else {
            throw BiliNativeError.transport("fid is required")
        }
        var act = p.int("act", default: 0)
        if act == 0 {
            act = p.bool("follow", default: true) ? 1 : 2
        }
        return try await endpoint("relationMod", p, method: "POST", query: [
            "statistics": ["{\"appId\":100,\"platform\":5}"],
            "x-bili-device-req-json": ["{\"platform\":\"web\",\"device\":\"pc\",\"spmid\":\"333.1387\"}"],
        ], form: [
            "fid": [String(fid)],
            "act": [String(act)],
            "re_src": [String(p.int("re_src", default: 11))],
            "gaia_source": ["web_main"],
            "spmid": ["333.1387"],
            "extend_content": ["{\"entity\":\"user\",\"entity_id\":\(fid),\"fp\":\"web\"}"],
        ])
    }

    /// Posts a comment.
    func addReply(_ p: BiliParams) async throws -> JSONValue {
        let oid = p.id("oid") ?? 0
        let message = p.string("message")
        guard oid > 0, !message.isEmpty else {
            throw BiliNativeError.transport("oid and message are required")
        }
        return try await endpoint("replyAdd", p, method: "POST", form: [
            "oid": [String(oid)],
            "type": [p.string("type", default: "1")],
            "message": [message],
            "root": [String(p.int("root", default: 0))],
            "parent": [String(p.int("parent", default: 0))],
        ])
    }

    /// Likes or dislikes a comment.
    func replyAction(_ p: BiliParams, endpoint name: String, actionKey: String) async throws -> JSONValue {
        let oid = p.id("oid") ?? 0
        let rpid = p.id("rpid") ?? 0
        guard oid > 0, rpid > 0 else {
            throw BiliNativeError.transport("oid and rpid are required")
        }
        return try await endpoint(name, p, method: "POST", form: [
            "oid": [String(oid)],
            "type": [p.string("type", default: "1")],
            "rpid": [String(rpid)],
            "action": [String(p.int(actionKey, default: 1))],
        ])
    }

    /// Deletes a comment.
    func deleteReply(_ p: BiliParams) async throws -> JSONValue {
        let oid = p.id("oid") ?? 0
        let rpid = p.id("rpid") ?? 0
        guard oid > 0, rpid > 0 else {
            throw BiliNativeError.transport("oid and rpid are required")
        }
        return try await endpoint("replyDel", p, method: "POST", form: [
            "oid": [String(oid)],
            "type": [p.string("type", default: "1")],
            "rpid": [String(rpid)],
        ])
    }

    /// Pins or unpins a comment.
    func topReply(_ p: BiliParams) async throws -> JSONValue {
        let oid = p.id("oid") ?? 0
        let rpid = p.id("rpid") ?? 0
        guard oid > 0, rpid > 0 else {
            throw BiliNativeError.transport("oid and rpid are required")
        }
        return try await endpoint("replyTop", p, method: "POST", form: [
            "oid": [String(oid)],
            "type": [p.string("type", default: "1")],
            "rpid": [String(rpid)],
        ])
    }

    /// Reports a comment.
    func reportReply(_ p: BiliParams) async throws -> JSONValue {
        let oid = p.id("oid") ?? 0
        let rpid = p.id("rpid") ?? 0
        guard oid > 0, rpid > 0 else {
            throw BiliNativeError.transport("oid and rpid are required")
        }
        return try await endpoint("replyReport", p, method: "POST", form: [
            "oid": [String(oid)],
            "type": [p.string("type", default: "1")],
            "rpid": [String(rpid)],
            "reason": [String(p.int("reason", default: 0))],
            "content": [p.string("content")],
        ])
    }

    /// Adds or removes resources in a favourite folder.
    func favBatch(_ p: BiliParams, adding: Bool) async throws -> JSONValue {
        var resources = BiliParams.scalarString(p.raw["resources"] ?? .null)
        if resources.isEmpty {
            resources = BiliParams.scalarString(p.raw["aids"] ?? .null)
        }
        guard !resources.isEmpty else {
            throw BiliNativeError.transport("resources is required (e.g. \"BV1xx411c7mD:2\")")
        }
        let idKey = adding ? "add_media_ids" : "del_media_ids"
        let mediaKey = adding ? "media_id" : "media_id"
        var ids = BiliParams.scalarString(p.raw[idKey] ?? .null)
        if ids.isEmpty {
            ids = BiliParams.scalarString(p.raw[mediaKey] ?? .null)
        }
        guard !ids.isEmpty else {
            throw BiliNativeError.transport("\(idKey) is required")
        }
        var form: [String: [String]] = ["resources": [resources]]
        if adding {
            form["add_media_ids"] = [ids]
            form["del_media_ids"] = [""]
        } else {
            form["del_media_ids"] = [ids]
            form["add_media_ids"] = [""]
        }
        return try await endpoint("favVideo", p, method: "POST", form: form)
    }

    /// The one-click like, coin and favourite.
    func tripleVideo(_ p: BiliParams) async throws -> JSONValue {
        guard let aid = try await requireAid(p) else {
            throw BiliNativeError.transport("bvid or aid is required")
        }
        return try await endpoint("ugcTriple", p, method: "POST", form: [
            "aid": [String(aid)],
            "eab_x": ["2"],
            "ramval": ["0"],
            "source": ["web_normal"],
            "ga": ["1"],
            "spmid": ["333.788.0.0"],
            "statistics": ["{\"appId\":100,\"platform\":5}"],
        ])
    }

    /// 喜欢 / 取消喜欢（`video.like` → `likeVideo`，app 签名）。
    func likeVideo(_ p: BiliParams) async throws -> JSONValue {
        guard let aid = try await requireAid(p) else {
            throw BiliNativeError.transport("bvid or aid is required")
        }
        let like = p.bool("like", default: true) ? "1" : "0"
        return try await endpoint("likeVideo", p, method: "POST", form: [
            "aid": [String(aid)],
            "like": [like],
        ])
    }

    /// 投币（`video.coin` → `coinVideo`，app 签名）。
    func coinVideo(_ p: BiliParams) async throws -> JSONValue {
        guard let aid = try await requireAid(p) else {
            throw BiliNativeError.transport("bvid or aid is required")
        }
        return try await endpoint("coinVideo", p, method: "POST", form: [
            "aid": [String(aid)],
            "multiply": [String(p.int("multiply", default: 1))],
            "select_like": [String(p.int("select_like", default: 0))],
        ])
    }

    /// 不感兴趣 / 撤销（`video.dislike` → `dislikeVideo`，app 签名）。
    func dislikeVideo(_ p: BiliParams) async throws -> JSONValue {
        guard let aid = try await requireAid(p) else {
            throw BiliNativeError.transport("bvid or aid is required")
        }
        let dislike = p.bool("dislike", default: true) ? "1" : "0"
        return try await endpoint("dislikeVideo", p, method: "POST", form: [
            "aid": [String(aid)],
            "dislike": [dislike],
        ])
    }

    /// Adds a video to the watch-later list.
    func addToLater(_ p: BiliParams) async throws -> JSONValue {
        var form: [String: [String]] = [:]
        let bvid = p.string("bvid")
        if !bvid.isEmpty {
            form["bvid"] = [bvid]
        }
        if let aid = p.id("aid"), aid > 0 {
            form["aid"] = [String(aid)]
        }
        guard !form.isEmpty else {
            throw BiliNativeError.transport("bvid or aid is required")
        }
        return try await endpoint("toViewLater", p, method: "POST", form: form)
    }

    /// Removes videos from the watch-later list.
    func removeFromLater(_ p: BiliParams) async throws -> JSONValue {
        let aids = BiliParams.scalarString(p.raw["aids"] ?? .null)
        guard !aids.isEmpty else {
            throw BiliNativeError.transport("aids is required")
        }
        return try await endpoint("toViewDel", p, method: "POST", form: ["resources": [aids]])
    }

    /// Empties the watch-later list.
    func clearLater(_ p: BiliParams) async throws -> JSONValue {
        return try await endpoint("toViewClear", p, method: "POST", form: ["jsonp": ["jsonp"]])
    }

    /// Removes entries from the watch history.
    func deleteHistory(_ p: BiliParams) async throws -> JSONValue {
        var kid = p.string("kid").trimmingCharacters(in: .whitespacesAndNewlines)
        if kid.isEmpty {
            kid = BiliParams.scalarString(p.raw["kids"] ?? .null)
        }
        guard !kid.isEmpty else {
            throw BiliNativeError.transport("kid is required")
        }
        return try await endpoint("delHistory", p, method: "POST", form: [
            "kid": [kid],
            "jsonp": ["jsonp"],
        ])
    }

    /// Empties the watch history.
    func clearHistory(_ p: BiliParams) async throws -> JSONValue {
        return try await endpoint("clearHistory", p, method: "POST", form: ["jsonp": ["jsonp"]])
    }

    /// Pauses or resumes the watch history.
    func pauseHistory(_ p: BiliParams) async throws -> JSONValue {
        return try await endpoint("pauseHistory", p, method: "POST", form: [
            "switch": [p.bool("pause", default: true) ? "true" : "false"],
            "jsonp": ["jsonp"],
        ])
    }

    /// The watch history pause status.
    func historyStatus(_ p: BiliParams) async throws -> JSONValue {
        return try await endpoint("historyStatus", p)
    }

    /// Marks the system notifications as read.
    func updateMessageCursor(_ p: BiliParams) async throws -> JSONValue {
        var query: [String: [String]] = ["cursor": [String(p.int("cursor", default: 0))]]
        let credential = await credentials.active()
        if !credential.csrf.isEmpty {
            query["csrf"] = [credential.csrf]
        }
        return try await endpoint("msgSysUpdateCursor", p, query: query)
    }

    /// Searches inside the accounts the user follows.
    func searchFollowings(_ p: BiliParams) async throws -> JSONValue {
        let name = p.string("name").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw BiliNativeError.transport("name is required")
        }
        var mid = p.int("vmid", default: 0)
        if mid <= 0 {
            mid = await credentials.active().mid
        }
        guard mid > 0 else {
            throw BiliNativeError.transport("vmid is required (no active account)")
        }
        return try await endpoint("followSearch", p, query: [
            "vmid": [String(mid)],
            "name": [name],
            "pn": [String(p.int("pn", default: 1))],
            "ps": [String(p.int("ps", default: 20))],
        ])
    }

    /// The video preview sheet (the storyboard images).
    func videoShot(_ p: BiliParams) async throws -> JSONValue {
        var query: [String: [String]] = [:]
        for key in ["bvid", "aid", "cid", "index"] where p.has(key) {
            query[key] = [p.string(key)]
        }
        return try await endpoint("videoshot", p, query: query)
    }

    /// Fetches a subtitle and renders it as WebVTT.
    func subtitleVTT(_ p: BiliParams) async throws -> JSONValue {
        let raw = p.string("url")
        guard let target = BiliNativeService.normalizeSubtitleURL(raw) else {
            throw BiliNativeError.transport("url must be an https Bilibili subtitle URL")
        }
        var request = URLRequest(url: URL(string: target)!)
        request.httpMethod = "GET"
        request.setValue("https://www.bilibili.com", forHTTPHeaderField: "Referer")
        request.setValue(BiliConstants.userAgentWeb, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 6
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw BiliNativeError.transport("fetch subtitle: status \((response as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object(let map) = root,
              let body = map["body"] else {
            throw BiliNativeError.transport("decode subtitle: unexpected body")
        }
        let (vtt, cues) = BiliNativeService.jsonToVTT(body)
        return .object([
            "content_type": .string("text/vtt"),
            "cue_count": .integer(Int64(cues)),
            "vtt": .string(vtt),
        ])
    }

    /// Renders Bilibili's subtitle JSON as WebVTT.
    static func jsonToVTT(_ body: JSONValue) -> (String, Int) {
        guard case .array(let items) = body else { return ("WEBVTT\n\n", 0) }
        var out = "WEBVTT\n\n"
        var count = 0
        for item in items {
            guard case .object(let cue) = item else { continue }
            let from = doubleValue(cue["from"]) ?? 0
            let to = doubleValue(cue["to"]) ?? 0
            let content = (cue["content"]?.stringValue ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !content.isEmpty, to >= from else { continue }
            out += vttTime(from)
            out += " --> "
            out += vttTime(to)
            out += "\n"
            out += content
            out += "\n\n"
            count += 1
        }
        return (out, count)
    }

    /// A number in any of the shapes the upstream answers use, with the
    /// fraction kept (the subtitle times need it).
    static func doubleValue(_ value: JSONValue?) -> Double? {
        guard let value else { return nil }
        switch value {
        case .integer(let number):
            return Double(number)
        case .number(let number):
            return number
        case .string(let text):
            return Double(text.trimmingCharacters(in: .whitespaces))
        default:
            return nil
        }
    }

    /// The WebVTT timestamp of a number of seconds.
    static func vttTime(_ seconds: Double) -> String {
        let value = max(0, seconds)
        let hours = Int(value) / 3600
        let minutes = (Int(value) % 3600) / 60
        let rest = value - Double(hours * 3600 + minutes * 60)
        return String(format: "%02d:%02d:%06.3f", hours, minutes, rest)
    }
}
