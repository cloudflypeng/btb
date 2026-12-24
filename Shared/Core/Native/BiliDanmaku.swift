import Foundation

/// The native danmaku actions.
///
/// Writing a danmaku, liking one, reporting one and recalling one are
/// ordinary form posts: they can go straight from the device. Reading a
/// danmaku segment still needs the gRPC path of the Go core.
extension BiliNativeService {
    /// Posts a danmaku on a video.
    func sendDanmaku(_ p: BiliParams) async throws -> JSONValue {
        let cid = p.id("cid") ?? 0
        let bvid = p.string("bvid")
        let message = p.string("msg")
        guard cid > 0, !bvid.isEmpty, !message.isEmpty else {
            throw BiliNativeError.transport("cid, bvid and msg are required")
        }
        var color = p.int("color", default: 16777215)
        let colorful = p.bool("colorful", default: false)
        if colorful {
            color = 16777215
        }
        var form: [String: [String]] = [
            "type": ["1"],
            "oid": [String(cid)],
            "msg": [message],
            "mode": [String(p.int("mode", default: 1))],
            "bvid": [bvid],
            "progress": [String(p.int("progress", default: 0))],
            "color": [String(color)],
            "fontsize": [String(p.int("fontsize", default: 25))],
            "pool": [String(p.int("pool", default: 0))],
            "rnd": [String(Int64(Date().timeIntervalSince1970 * 1_000_000))],
        ]
        if colorful {
            form["colorful"] = ["60001"]
        }
        if p.has("checkbox_type") {
            form["checkbox_type"] = [String(p.int("checkbox_type", default: 0))]
        }
        if let aid = p.id("aid"), aid > 0 {
            form["aid"] = [String(aid)]
        }
        return try await endpoint("shootDanmaku", p, method: "POST", form: form)
    }

    /// Likes or unlikes a danmaku.
    func likeDanmaku(_ p: BiliParams) async throws -> JSONValue {
        let cid = p.id("cid") ?? 0
        let id = p.id("id") ?? 0
        guard cid > 0, id > 0 else {
            throw BiliNativeError.transport("cid and id are required")
        }
        let op = p.bool("like", default: true) ? 1 : 2
        return try await endpoint("danmakuLike", p, method: "POST", form: [
            "op": [String(op)],
            "dmid": [String(id)],
            "oid": [String(cid)],
            "platform": ["web_player"],
            "polaris_app_id": ["100"],
            "polaris_platform": ["5"],
            "spmid": ["333.788.0.0"],
            "from_spmid": ["333.788.0.0"],
            "statistics": ["{\"appId\":100,\"platform\":5,\"abtest\":\"\",\"version\":\"\"}"],
        ])
    }

    /// Reports a danmaku.
    func reportDanmaku(_ p: BiliParams) async throws -> JSONValue {
        let cid = p.id("cid") ?? 0
        let id = p.id("id") ?? 0
        guard cid > 0, id > 0 else {
            throw BiliNativeError.transport("cid and id are required")
        }
        var form: [String: [String]] = [
            "cid": [String(cid)],
            "dmid": [String(id)],
            "reason": [String(p.int("reason", default: 0))],
            "block": [p.bool("block", default: false) ? "true" : "false"],
            "originCid": [String(cid)],
            "polaris_app_id": ["100"],
            "polaris_platform": ["5"],
            "spmid": ["333.788.0.0"],
            "from_spmid": ["333.788.0.0"],
            "statistics": ["{\"appId\":100,\"platform\":5,\"abtest\":\"\",\"version\":\"\"}"],
        ]
        let content = p.string("content")
        if !content.isEmpty {
            form["content"] = [content]
        }
        return try await endpoint("danmakuReport", p, method: "POST", form: form)
    }

    /// Recalls a danmaku the account posted.
    func recallDanmaku(_ p: BiliParams) async throws -> JSONValue {
        let cid = p.id("cid") ?? 0
        let id = p.id("id") ?? 0
        guard cid > 0, id > 0 else {
            throw BiliNativeError.transport("cid and id are required")
        }
        return try await endpoint("danmakuRecall", p, method: "POST", form: [
            "dmid": [String(id)],
            "cid": [String(cid)],
            "type": ["1"],
        ])
    }
}
