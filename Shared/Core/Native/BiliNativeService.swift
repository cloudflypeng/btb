import Foundation
import os

/// The native implementation of the core's read-only methods.
///
/// Each method mirrors one handler of the Go core, but runs on the device:
/// the request goes straight to Bilibili through `URLSession` instead of
/// travelling through the embedded framework as a JSON-RPC string. The
/// result keeps the shape the Go core returned, so the app's decoding stays
/// untouched.
actor BiliNativeService {
    let client: BiliClient
    let credentials: BiliCredentialStore
    /// The native download manager (the Go core's `downloads` manager).
    let downloads: BiliDownloadManager
    /// The renderer session driven by the native cast client. A session that
    /// was started by the embedded core stays there: every native session
    /// lookup that misses raises `needsEmbeddedCore`.
    var activeCastSession: BiliCastSession?

    init(client: BiliClient, credentials: BiliCredentialStore, dataDirectory: URL) {
        self.client = client
        self.credentials = credentials
        self.downloads = BiliDownloadManager(
            client: client,
            directory: dataDirectory.appendingPathComponent("downloads", isDirectory: true)
        )
    }

    static let diagLog = Logger(subsystem: "com.cloudflypeng.btb.mobile", category: "core")
    static let version = "0.5.0-native"

    /// Whether this service knows the method.
    nonisolated static func supports(_ method: String) -> Bool {
        switch method {
        case "core.ping", "core.version", "core.capabilities",
             "video.recommend", "video.hot", "video.rank", "video.info",
             "video.related", "video.relation", "video.tags", "video.online",
             "video.ai_conclusion",
             "dynamic.feed", "dynamic.space", "dynamic.detail",
             "user.me", "user.info", "user.stat", "user.card", "user.videos",
             "user.history", "user.later", "user.followings", "user.followers",
             "user.follow_tags", "user.follow_tag_members", "user.relation",
             "user.folders", "user.sub_folders", "user.blacklist",
             "search.default", "search.all", "search.type", "search.suggest",
             "search.trending", "search.hot",
             "msg.unread", "msg.system", "msg.ats", "msg.replies", "msg.likes",
             "reply.list", "reply.replies",
             "fav.folders", "fav.all_folders", "fav.info", "fav.list",
             "fav.create_folder", "fav.edit_folder", "fav.delete_folder",
             "topic.square", "topic.feed", "topic.detail",
             "article.view", "article.info", "article.rank",
             "player.resolve", "player.progress",
             "stream.start", "stream.stop",
             "danmaku.send", "danmaku.like", "danmaku.report", "danmaku.recall",
             "danmaku.seg", "danmaku.seg_raw",
             "user.follow", "user.follow_search",
             "reply.add", "reply.like", "reply.hate", "reply.report", "reply.delete", "reply.top",
             "fav.add", "fav.remove", "video.triple",
             "video.like", "video.coin", "video.dislike",
             "user.later.add", "user.later.del", "user.later.clear",
             "history.delete", "history.clear", "history.pause", "history.status",
             "msg.update_cursor", "player.videoshot", "video.subtitle_vtt",
             "video.weekly", "misc.music_detail",
             "live.following", "live.send_msg", "live.connect", "live.disconnect",
             "live.play",
             "auth.qr.generate", "auth.qr.poll",
             "auth.sms.send", "auth.sms.login",
             "auth.logout", "auth.accounts", "auth.account.use",
             "cast.discover", "cast.play", "cast.stop", "cast.status",
             "download.start", "download.list", "download.status",
             "download.pause", "download.resume", "download.remove",
             "download.url", "download.config":
            return true
        default:
            return false
        }
    }

    /// The event stream of the native background work (downloads). The
    /// transport merges it with the embedded core's stream.
    func nativeEventStream() async -> AsyncStream<CoreEvent> {
        await BiliNativeEventHub.shared.events()
    }

    /// Prepares the service: it fetches the WBI signing key once so the first
    /// request is signed.
    func prepare() async {
        await client.prepare()
    }

    /// Whether the method only reads. A failed read can safely be retried by
    /// the embedded core; a failed write must not be repeated.
    nonisolated static func isReadOnly(_ method: String) -> Bool {
        switch method {
        case "core.ping", "core.version", "core.capabilities",
             "video.recommend", "video.hot", "video.rank", "video.info",
             "video.related", "video.relation", "video.tags", "video.online",
             "video.ai_conclusion", "video.weekly",
             "dynamic.feed", "dynamic.space", "dynamic.detail",
             "user.me", "user.info", "user.stat", "user.card", "user.videos",
             "user.history", "user.later", "user.followings", "user.followers",
             "user.follow_tags", "user.follow_tag_members", "user.relation",
             "user.folders", "user.sub_folders", "user.blacklist",
             "user.follow_search",
             "search.default", "search.all", "search.type", "search.suggest",
             "search.trending", "search.hot",
             "msg.unread", "msg.system", "msg.ats", "msg.replies", "msg.likes",
             "reply.list", "reply.replies",
             "fav.folders", "fav.all_folders", "fav.info", "fav.list",
             "topic.square", "topic.feed", "topic.detail",
             "article.view", "article.info", "article.rank",
             "player.resolve", "player.videoshot", "video.subtitle_vtt",
             "danmaku.seg", "danmaku.seg_raw",
             "misc.music_detail",
             "live.following", "live.connect", "live.disconnect",
             "cast.discover", "cast.status",
             "download.list", "download.status", "download.url", "download.config":
            return true
        default:
            return false
        }
    }

    /// Runs one method. Throws `BiliNativeError.needsEmbeddedCore` when the
    /// request needs the Go core (the app signature, a gRPC call, a stream).
    func run(_ method: String, _ params: [String: JSONValue]) async throws -> JSONValue {
        let p = BiliParams(params)
        switch method {
        case "core.ping":
            return .object([
                "pong": .bool(true),
                "time": .integer(Int64(Date().timeIntervalSince1970 * 1000)),
            ])
        case "core.version":
            return .object([
                "name": .string("bbcore-swift"),
                "version": .string(BiliNativeService.version),
                "protocol": .integer(1),
            ])
        case "core.capabilities":
            return .object([
                "name": .string("bbcore-swift"),
                "version": .string(BiliNativeService.version),
                "protocol": .integer(1),
                "event_protocol": .integer(1),
                "features": .object([
                    "events": .bool(true),
                    "native_http": .bool(true),
                ]),
            ])

        // MARK: Video

        case "video.recommend":
            return try await videoRecommend(p)
        case "video.hot":
            return try await endpoint("hotList", p, query: [
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 20))],
            ])
        case "video.rank":
            let ranked = try await endpoint("getRankApi", p, query: [
                "rid": [String(p.int("rid", default: 0))],
                "type": [p.string("type", default: "all")],
            ])
            // Diagnostic: the ranking list's shape and size, so an empty
            // ranking tab can be traced to the response instead of guessed.
            if case .object(let root) = ranked {
                let code = root["code"]?.intValue ?? -1
                let data = root["data"]?.objectValue ?? [:]
                let list = data["list"]?.arrayValue ?? []
                let first = list.first?.objectValue ?? [:]
                let owner = first["owner"]?.objectValue ?? [:]
                let stat = first["stat"]?.objectValue ?? [:]
                Self.diagLog.info("rank raw code=\(code, privacy: .public) list=\(list.count, privacy: .public) dataKeys=\(data.keys.sorted().joined(separator: ","), privacy: .public) itemKeys=\(first.keys.sorted().joined(separator: ","), privacy: .public) ownerKeys=\(owner.keys.sorted().joined(separator: ","), privacy: .public) statKeys=\(stat.keys.sorted().joined(separator: ","), privacy: .public)")
            }
            return ranked
        case "video.info":
            return try await endpoint("videoIntro", p, query: try videoIdentity(p))
        case "video.related":
            return try await endpoint("relatedList", p, query: try videoIdentity(p))
        case "video.relation":
            return try await videoRelation(p)
        case "video.tags":
            let bvid = p.string("bvid")
            guard !bvid.isEmpty else {
                throw BiliNativeError.transport("bvid is required")
            }
            return try await endpoint("videoTags", p, query: ["bvid": [bvid]])
        case "video.online":
            var query: [String: [String]] = [:]
            for key in ["aid", "bvid", "cid"] where p.has(key) {
                query[key] = [p.string(key)]
            }
            return try await endpoint("onlineTotal", p, query: query)
        case "video.ai_conclusion":
            guard let aid = try await requireAid(p) else {
                throw BiliNativeError.transport("bvid or aid is required")
            }
            var query: [String: [String]] = ["aid": [String(aid)]]
            if let cid = p.id("cid"), cid > 0 {
                query["cid"] = [String(cid)]
            }
            if let upMid = p.id("up_mid"), upMid > 0 {
                query["up_mid"] = [String(upMid)]
            }
            return try await endpoint("aiConclusion", p, query: query)

        // MARK: Dynamic

        case "dynamic.feed":
            return try await dynamicFeed(p)
        case "dynamic.space":
            return try await dynamicSpace(p)
        case "dynamic.detail":
            return try await dynamicDetail(p)

        // MARK: User

        case "user.me":
            return try await client.callRaw(
                base: "api",
                path: BiliConstants.navPath,
                method: "GET"
            )
        case "user.info":
            return try await userInfo(p)
        case "user.stat":
            guard let mid = p.id("mid"), mid > 0 else {
                throw BiliNativeError.transport("mid is required")
            }
            return try await endpoint("userStat", p, query: ["vmid": [String(mid)]])
        case "user.card":
            guard let mid = p.id("mid"), mid > 0 else {
                throw BiliNativeError.transport("mid is required")
            }
            return try await endpoint("memberCardInfo", p, query: [
                "mid": [String(mid)],
                "photo": ["false"],
            ])
        case "user.videos":
            return try await userVideos(p)
        case "user.history":
            var query: [String: [String]] = [
                "type": [p.string("type", default: "archive")],
                "ps": [String(p.int("ps", default: 20))],
                "max": [String(p.int("max", default: 0))],
                "view_at": [String(p.int("view_at", default: 0))],
            ]
            let business = p.string("business")
            if !business.isEmpty {
                query["business"] = [business]
            }
            return try await endpoint("historyList", p, query: query)
        case "user.later":
            return try await endpoint("seeYouLater", p, query: [
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 20))],
                "viewed": [String(p.int("viewed", default: 0))],
                "key": [p.string("key")],
                "asc": [p.bool("asc", default: false) ? "true" : "false"],
                "need_split": ["true"],
                "web_location": ["333.881"],
            ])
        case "user.followings":
            return try await relationList(p, endpoint: "followings")
        case "user.followers":
            return try await relationList(p, endpoint: "fans")
        case "user.follow_tags":
            return try await endpoint("followUpTag", p)
        case "user.follow_tag_members":
            guard let tagID = p.id("tagid") else {
                throw BiliNativeError.transport("tagid is required")
            }
            return try await endpoint("followUpGroup", p, query: [
                "tagid": [String(tagID)],
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 20))],
                "order_type": [p.string("order_type")],
            ])
        case "user.relation":
            guard let mid = p.id("mid") ?? p.id("fid"), mid > 0 else {
                throw BiliNativeError.transport("mid is required")
            }
            return try await endpoint("relation", p, query: ["fid": [String(mid)]])
        case "user.folders":
            return try await folderList(p, endpoint: "userFavFolder")
        case "user.sub_folders":
            return try await folderList(p, endpoint: "userSubFolder")
        case "user.blacklist":
            return try await endpoint("blackList", p, query: [
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 50))],
                "re_version": ["0"],
                "jsonp": ["jsonp"],
            ])

        // MARK: Search

        case "search.default":
            return try await endpoint("searchDefault", p, query: [
                "web_location": ["333.1365"],
            ])
        case "search.all":
            return try await searchAll(p)
        case "search.type":
            return try await searchType(p)
        case "search.suggest":
            let term = p.string("term")
            guard !term.isEmpty else {
                throw BiliNativeError.transport("term is required")
            }
            return try await endpoint("searchSuggest", p, query: [
                "term": [term],
                "highlight": ["0"],
                "spmid": ["333.1365"],
                "web_location": ["333.1365"],
            ])
        case "search.trending":
            return try await endpoint("searchTrending", p, query: [
                "limit": [String(p.int("limit", default: 30))],
            ])
        case "search.hot":
            return try await endpoint("hotSearchList", p)

        // MARK: Messages

        case "msg.unread":
            return try await endpoint("msgFeedUnread", p, query: [
                "type": [p.string("type", default: "all")],
                "long": [p.string("long", default: "0")],
            ])
        case "msg.system":
            return try await endpoint("msgSysNotify", p, query: [
                "cursor": [String(p.int("cursor", default: 0))],
                "page_size": [String(p.int("page_size", default: 20))],
                "mobi_app": ["web"],
                "build": ["0"],
                "web_location": ["333.40164"],
            ])
        case "msg.ats":
            return try await endpoint("msgFeedAt", p, query: [
                "id": [String(p.int("cursor", default: 0))],
                "at_time": [String(p.int("cursor_time", default: 0))],
                "platform": ["web"],
                "mobi_app": ["web"],
                "build": ["0"],
                "web_location": ["333.40164"],
            ])
        case "msg.replies":
            return try await endpoint("msgFeedReply", p, query: [
                "id": [String(p.int("cursor", default: 0))],
                "reply_time": [String(p.int("cursor_time", default: 0))],
                "platform": ["web"],
                "mobi_app": ["web"],
                "build": ["0"],
                "web_location": ["333.40164"],
            ])
        case "msg.likes":
            return try await endpoint("msgFeedLike", p, query: [
                "id": [String(p.int("cursor", default: 0))],
                "like_time": [String(p.int("cursor_time", default: 0))],
                "platform": ["web"],
                "mobi_app": ["web"],
                "build": ["0"],
                "web_location": ["333.40164"],
            ])

        // MARK: Replies

        case "reply.list":
            return try await replyList(p)
        case "reply.replies":
            guard let oid = p.id("oid"), oid > 0,
                  let root = p.id("root"), root > 0 else {
                throw BiliNativeError.transport("oid and root are required")
            }
            return try await endpoint("replyReplyList", p, query: [
                "oid": [String(oid)],
                "root": [String(root)],
                "type": [String(p.int("type", default: 1))],
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 20))],
                "sort": [String(p.int("sort", default: 0))],
            ])

        // MARK: Favourites

        case "fav.all_folders":
            let mid = try await defaultMid(p)
            return try await endpoint("favFolder", p, query: ["up_mid": [String(mid)]])
        case "fav.folders":
            let mid = try await defaultMid(p)
            return try await endpoint("userFavFolder", p, query: [
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 20))],
                "up_mid": [String(mid)],
            ])
        case "fav.info":
            guard let mediaID = p.id("media_id"), mediaID > 0 else {
                throw BiliNativeError.transport("media_id is required")
            }
            return try await endpoint("favFolderInfo", p, query: ["media_id": [String(mediaID)]])
        case "fav.list":
            guard let mediaID = p.id("media_id"), mediaID > 0 else {
                throw BiliNativeError.transport("media_id is required")
            }
            return try await endpoint("favResourceList", p, query: [
                "media_id": [String(mediaID)],
                "pn": [String(p.int("pn", default: 1))],
                "ps": [String(p.int("ps", default: 20))],
                "keyword": [p.string("keyword")],
                "order": [p.string("order", default: "mtime")],
                "type": [String(p.int("type", default: 0))],
                "tid": ["0"],
                "platform": ["web"],
            ])

        // MARK: Topics

        case "topic.square":
            var query: [String: [String]] = [
                "page_size": [String(p.int("page_size", default: 20))],
            ]
            if p.int("page", default: 1) > 1 {
                query["page"] = [String(p.int("page", default: 1))]
            }
            return try await endpoint("topicPubSearch", p, query: query)
        case "topic.feed":
            guard let topicID = p.id("topic_id"), topicID > 0 else {
                throw BiliNativeError.transport("topic_id is required")
            }
            var query: [String: [String]] = [
                "topic_id": [String(topicID)],
                "page_size": [String(p.int("page_size", default: 20))],
            ]
            let offset = p.string("offset")
            if !offset.isEmpty {
                query["offset"] = [offset]
            }
            let topicName = p.string("topic_name")
            if !topicName.isEmpty {
                query["topic_name"] = [topicName]
            }
            return try await endpoint("topicFeed", p, query: query)
        case "topic.detail":
            guard let topicID = p.id("topic_id"), topicID > 0 else {
                throw BiliNativeError.transport("topic_id is required")
            }
            return try await endpoint("topicTop", p, query: ["topic_id": [String(topicID)]])

        // MARK: Articles

        case "article.view":
            guard let id = articleID(p), id > 0 else {
                throw BiliNativeError.transport("article_id is required")
            }
            return try await endpoint("articleView", p, query: ["id": [String(id)]])
        case "article.info":
            guard let id = articleID(p), id > 0 else {
                throw BiliNativeError.transport("article_id is required")
            }
            return try await endpoint("articleInfo", p, query: ["id": [String(id)]])
        case "article.rank":
            return try await client.callRaw(
                base: "api",
                path: "/x/article/rank/list",
                method: "GET",
                query: [
                    "cid": [String(p.int("category_id", default: 0))],
                    "type": [String(p.int("type", default: 0))],
                    "pn": [String(p.int("page", default: 1))],
                    "ps": [String(p.int("page_size", default: 20))],
                ],
                sign: "wbi"
            )

        // MARK: Playback

        case "player.resolve":
            return try await resolvePlayer(p)
        case "player.progress":
            return try await reportProgress(p)

        case "stream.start":
            return try await streamStart(p)
        case "stream.stop":
            return try await streamStop(p)

        // MARK: Danmaku

        case "danmaku.send":
            return try await sendDanmaku(p)
        case "danmaku.seg":
            return try await danmakuSeg(p)
        case "danmaku.seg_raw":
            return try await danmakuSegRaw(p)
        case "danmaku.like":
            return try await likeDanmaku(p)
        case "danmaku.report":
            return try await reportDanmaku(p)
        case "danmaku.recall":
            return try await recallDanmaku(p)

        // MARK: Actions

        case "user.follow":
            return try await followUser(p)
        case "user.follow_search":
            return try await searchFollowings(p)
        case "reply.add":
            return try await addReply(p)
        case "reply.like":
            return try await replyAction(p, endpoint: "likeReply", actionKey: "action")
        case "reply.hate":
            return try await replyAction(p, endpoint: "hateReply", actionKey: "action")
        case "reply.report":
            return try await reportReply(p)
        case "reply.delete":
            return try await deleteReply(p)
        case "reply.top":
            return try await topReply(p)
        case "fav.add":
            return try await favBatch(p, adding: true)
        case "fav.remove":
            return try await favBatch(p, adding: false)
        case "fav.create_folder":
            return try await createFavoriteFolder(p)
        case "fav.edit_folder":
            return try await editFavoriteFolder(p)
        case "fav.delete_folder":
            return try await deleteFavoriteFolders(p)
        case "video.triple":
            return try await tripleVideo(p)
        case "video.like":
            return try await likeVideo(p)
        case "video.coin":
            return try await coinVideo(p)
        case "video.dislike":
            return try await dislikeVideo(p)
        case "user.later.add":
            return try await addToLater(p)
        case "user.later.del":
            return try await removeFromLater(p)
        case "user.later.clear":
            return try await clearLater(p)
        case "history.delete":
            return try await deleteHistory(p)
        case "history.clear":
            return try await clearHistory(p)
        case "history.pause":
            return try await pauseHistory(p)
        case "history.status":
            return try await historyStatus(p)
        case "msg.update_cursor":
            return try await updateMessageCursor(p)
        case "player.videoshot":
            return try await videoShot(p)
        case "video.subtitle_vtt":
            return try await subtitleVTT(p)

        // MARK: Discover and misc

        case "video.weekly":
            let number = p.id("number") ?? 0
            if number <= 0 {
                return try await endpoint("popularSeriesList", p)
            }
            return try await endpoint("popularSeriesOne", p, query: ["number": [String(number)]])
        case "misc.music_detail":
            let musicID = p.string("music_id")
            guard !musicID.isEmpty else {
                throw BiliNativeError.transport("music_id is required")
            }
            return try await endpoint("bgmDetail", p, query: [
                "music_id": [musicID],
                "relation_from": ["bgm_page"],
            ])

        // MARK: Live

        case "live.following":
            return try await liveFollowing(p)
        case "live.send_msg":
            return try await liveSendMsg(p)
        case "live.connect":
            return try await liveConnect(p)
        case "live.disconnect":
            return try await liveDisconnect(p)
        case "live.play":
            return try await livePlay(p)

        // MARK: Cast

        case "cast.discover":
            return try await castDiscover(p)
        case "cast.play":
            return try await castPlay(p)
        case "cast.stop":
            return try await castStop(p)
        case "cast.status":
            return try await castStatus(p)

        // MARK: Download

        case "download.start":
            return try await downloadStart(p)
        case "download.list":
            return try await downloadList(p)
        case "download.status":
            return try await downloadStatus(p)
        case "download.pause":
            return try await downloadPause(p)
        case "download.resume":
            return try await downloadResume(p)
        case "download.remove":
            return try await downloadRemove(p)
        case "download.url":
            return try await downloadURL(p)
        case "download.config":
            return try await downloadConfig(p)

        // MARK: Auth

        case "auth.qr.generate":
            return try await self.`auth.qr.generate`(p)
        case "auth.qr.poll":
            return try await self.`auth.qr.poll`(p)
        case "auth.sms.send":
            return try await self.`auth.sms.send`(p)
        case "auth.sms.login":
            return try await self.`auth.sms.login`(p)
        case "auth.logout":
            return try await self.`auth.logout`(p)
        case "auth.accounts":
            return try await self.`auth.accounts`(p)
        case "auth.account.use":
            return try await self.`auth.account.use`(p)

        default:
            throw BiliNativeError.needsEmbeddedCore("原生核心暂不支持 \(method)")
        }
    }

    // MARK: - Shared helpers

    /// Calls one endpoint from the registry.
    func endpoint(
        _ name: String,
        _ params: BiliParams,
        method: String = "GET",
        query: [String: [String]] = [:],
        form: [String: [String]]? = nil,
        headers: [String: String] = [:]
    ) async throws -> JSONValue {
        try await client.call(
            endpoint: name,
            method: method,
            query: query,
            form: form,
            headers: headers
        )
    }

    /// The video identity (`bvid` or `aid`) the endpoint needs.
    func videoIdentity(_ p: BiliParams) throws -> [String: [String]] {
        let bvid = p.string("bvid")
        if !bvid.isEmpty {
            return ["bvid": [bvid]]
        }
        if let aid = p.id("aid"), aid > 0 {
            return ["aid": [String(aid)]]
        }
        throw BiliNativeError.transport("bvid or aid is required")
    }

    /// The video id, resolving a `bvid` into an `aid` when needed.
    func requireAid(_ p: BiliParams) async throws -> Int64? {
        if let aid = p.id("aid"), aid > 0 {
            return aid
        }
        let bvid = p.string("bvid")
        guard !bvid.isEmpty else { return nil }
        let detail = try await client.call(
            endpoint: "videoIntro",
            method: "GET",
            query: ["bvid": [bvid]]
        )
        guard case .object(let root) = detail,
              case .object(let data)? = root["data"] else {
            return nil
        }
        switch data["aid"] {
        case .integer(let value):
            return value
        case .number(let value):
            return Int64(value)
        default:
            return nil
        }
    }

    private func defaultMid(_ p: BiliParams) async throws -> Int64 {
        if let mid = p.id("mid"), mid > 0 {
            return mid
        }
        if let mid = p.id("up_mid"), mid > 0 {
            return mid
        }
        let active = await credentials.active().mid
        guard active > 0 else {
            throw BiliNativeError.transport("mid is required (no active account)")
        }
        return active
    }

    private func articleID(_ p: BiliParams) -> Int64? {
        if let id = p.id("article_id"), id > 0 {
            return id
        }
        return p.id("id")
    }

    private func videoRecommend(_ p: BiliParams) async throws -> JSONValue {
        let ps = p.int("ps", default: 15)
        let freshIndex = p.int("fresh_idx", default: 0)
        let query: [String: [String]]
        if p.bool("desktop", default: false) {
            query = [
                "plat": ["1"],
                "feed_version": ["V1"],
                "ps": [String(ps)],
                "fresh_idx": [String(freshIndex)],
                "fresh_type": [freshIndex == 0 ? "0" : "4"],
                "x_num": ["3"],
                "y_num": ["4"],
                "pc_wx_install": ["0"],
                "pc_wx_gm_install": ["0"],
            ]
        } else {
            query = [
                "version": ["1"],
                "feed_version": ["V8"],
                "homepage_ver": ["1"],
                "ps": [String(ps)],
                "fresh_idx": [String(freshIndex)],
                "brush": [String(freshIndex)],
                "fresh_type": ["4"],
            ]
        }
        let value = try await endpoint("recommendListWeb", p, query: query)
        // Diagnostic: the home feed's shape and size, so an empty home can
        // be traced to the response instead of guessed at.
        if case .object(let root) = value {
            let code = root["code"]?.intValue ?? -1
            let data = root["data"]?.objectValue ?? [:]
            let items = data["item"]?.arrayValue ?? []
            let first = items.first?.objectValue ?? [:]
            Self.diagLog.info("recommend raw code=\(code, privacy: .public) items=\(items.count, privacy: .public) itemKeys=\(first.keys.sorted().joined(separator: ","), privacy: .public) ownerKeys=\((first["owner"]?.objectValue ?? [:]).keys.sorted().joined(separator: ","), privacy: .public)")
        }
        return value
    }

    private func videoRelation(_ p: BiliParams) async throws -> JSONValue {
        let bvid = p.string("bvid")
        var aid = p.id("aid") ?? 0
        if aid <= 0 {
            guard !bvid.isEmpty else {
                throw BiliNativeError.transport("bvid or aid is required")
            }
            guard let resolved = try await requireAid(p) else {
                throw BiliNativeError.transport("无法解析视频 aid")
            }
            aid = resolved
        }
        var query: [String: [String]] = ["aid": [String(aid)]]
        if !bvid.isEmpty {
            query["bvid"] = [bvid]
        }
        return try await endpoint("videoRelation", p, query: query)
    }

    private func dynamicFeed(_ p: BiliParams) async throws -> JSONValue {
        var query: [String: [String]] = ["features": [BiliConstants.dynamicFeatures]]
        if let hostMid = p.id("host_mid"), hostMid > 0 {
            query["host_mid"] = [String(hostMid)]
        } else {
            query["type"] = [p.string("type", default: "all")]
        }
        let offset = p.string("offset")
        if !offset.isEmpty {
            query["offset"] = [offset]
        }
        return try await endpoint("followDynamic", p, query: query)
    }

    private func dynamicSpace(_ p: BiliParams) async throws -> JSONValue {
        guard let mid = p.id("mid") ?? p.id("host_mid"), mid > 0 else {
            throw BiliNativeError.transport("mid is required")
        }
        let query: [String: [String]] = [
            "offset": [p.string("offset")],
            "host_mid": [String(mid)],
            "timezone_offset": ["-480"],
            "features": [BiliConstants.dynamicFeatures],
            "platform": ["web"],
            "web_location": ["333.1387"],
            "dm_img_list": ["[]"],
            "dm_img_str": [BiliNativeService.randomBase64(16)],
            "dm_cover_img_str": [BiliNativeService.randomBase64(32)],
            "dm_img_inter": ["{\"ds\":[],\"wh\":[0,0,0],\"of\":[0,0,0]}"],
            "x-bili-device-req-json": ["{\"platform\":\"web\",\"device\":\"pc\",\"spmid\":\"333.1387\"}"],
        ]
        return try await endpoint("memberDynamic", p, query: query, headers: [
            "origin": "https://space.bilibili.com",
            "referer": "https://space.bilibili.com/\(mid)/dynamic",
        ])
    }

    private func dynamicDetail(_ p: BiliParams) async throws -> JSONValue {
        var query: [String: [String]] = [
            "timezone_offset": ["-480"],
            "features": [BiliConstants.dynamicDetailFeatures],
            "gaia_source": ["Athena"],
            "web_location": ["333.1330"],
            "x-bili-device-req-json": ["{\"platform\":\"web\",\"device\":\"pc\",\"spmid\":\"333.1330\"}"],
        ]
        for key in ["id", "rid", "type"] where p.has(key) {
            query[key] = [p.string(key)]
        }
        guard query["id"] != nil else {
            throw BiliNativeError.transport("id is required")
        }
        let credential = await credentials.active()
        if !credential.csrf.isEmpty {
            query["csrf"] = [credential.csrf]
        }
        return try await endpoint("dynamicDetail", p, query: query)
    }

    private func userInfo(_ p: BiliParams) async throws -> JSONValue {
        guard let mid = p.id("mid"), mid > 0 else {
            throw BiliNativeError.transport("mid is required")
        }
        let result = try await endpoint("memberInfo", p, query: ["mid": [String(mid)]], headers: [
            "origin": "https://space.bilibili.com",
            "referer": "https://space.bilibili.com/\(mid)/dynamic",
        ])
        if BiliNativeService.code(result) == 0 {
            return result
        }
        // The space info endpoint is sometimes challenged by risk control even
        // when the card endpoint answers: fall back to the card.
        let card = try await endpoint("memberCardInfo", p, query: [
            "mid": [String(mid)],
            "photo": ["false"],
        ])
        guard let synthesized = BiliNativeService.memberInfoFromCard(mid: mid, card: card) else {
            return result
        }
        return synthesized
    }

    private func userVideos(_ p: BiliParams) async throws -> JSONValue {
        guard let mid = p.id("mid"), mid > 0 else {
            throw BiliNativeError.transport("mid is required")
        }
        var query: [String: [String]] = [
            "mid": [String(mid)],
            "ps": [String(p.int("ps", default: 30))],
            "tid": [String(p.int("tid", default: 0))],
            "pn": [String(p.int("pn", default: 1))],
            "order": [p.string("order", default: "pubdate")],
            "platform": ["web"],
            "web_location": ["333.1387"],
            "order_avoided": ["true"],
            "dm_img_list": ["[]"],
            "dm_img_str": [BiliNativeService.randomBase64(16)],
            "dm_cover_img_str": [BiliNativeService.randomBase64(32)],
            "dm_img_inter": ["{\"ds\":[],\"wh\":[0,0,0],\"of\":[0,0,0]}"],
        ]
        let keyword = p.string("keyword")
        if !keyword.isEmpty {
            query["keyword"] = [keyword]
        }
        let special = p.string("special_type")
        if !special.isEmpty {
            query["special_type"] = [special]
        }
        let result = try await endpoint("searchArchive", p, query: query, headers: [
            "origin": "https://space.bilibili.com",
            "referer": "https://space.bilibili.com/\(mid)",
        ])
        if BiliNativeService.code(result) != 0 {
            // The Go core answers this one from the app endpoint, which needs
            // the app key: let the embedded core deal with it.
            throw BiliNativeError.needsEmbeddedCore("空间视频列表需要 app 接口")
        }
        return result
    }

    private func relationList(_ p: BiliParams, endpoint name: String) async throws -> JSONValue {
        var mid = p.id("vmid") ?? 0
        if mid <= 0 {
            mid = p.id("mid") ?? 0
        }
        if mid <= 0 {
            mid = await credentials.active().mid
        }
        guard mid > 0 else {
            throw BiliNativeError.transport("vmid is required (no active account)")
        }
        return try await endpoint(name, p, query: [
            "vmid": [String(mid)],
            "pn": [String(p.int("pn", default: 1))],
            "ps": [String(p.int("ps", default: 20))],
            "order": ["desc"],
            "order_type": [p.string("order_type")],
        ])
    }

    private func folderList(_ p: BiliParams, endpoint name: String) async throws -> JSONValue {
        let mid = try await defaultMid(p)
        var query: [String: [String]] = [
            "pn": [String(p.int("pn", default: 1))],
            "ps": [String(p.int("ps", default: 20))],
            "up_mid": [String(mid)],
        ]
        if name == "userSubFolder" {
            query["platform"] = ["web"]
        }
        return try await endpoint(name, p, query: query)
    }

    private func searchAll(_ p: BiliParams) async throws -> JSONValue {
        let keyword = p.string("keyword")
        guard !keyword.isEmpty else {
            throw BiliNativeError.transport("keyword is required")
        }
        var query: [String: [String]] = [
            "keyword": [keyword],
            "page": [String(p.int("page", default: 1))],
            "page_size": [String(p.int("page_size", default: 20))],
            "platform": ["pc"],
            "web_location": ["1430654"],
        ]
        let order = p.string("order")
        if !order.isEmpty {
            query["order"] = [order]
        }
        return try await endpoint("searchAll", p, query: query)
    }

    private func searchType(_ p: BiliParams) async throws -> JSONValue {
        let keyword = p.string("keyword")
        guard !keyword.isEmpty else {
            throw BiliNativeError.transport("keyword is required")
        }
        let searchType = p.string("search_type", default: "video")
        var query: [String: [String]] = [
            "search_type": [searchType],
            "keyword": [keyword],
            "page": [String(p.int("page", default: 1))],
            "page_size": [String(p.int("page_size", default: 20))],
            "platform": ["pc"],
            "web_location": ["1430654"],
        ]
        for key in ["order", "duration", "tids", "order_sort", "user_type", "category_id", "pubtime_begin_s", "pubtime_end_s", "gaia_vtoken"] where p.has(key) {
            query[key] = [p.string(key)]
        }
        return try await endpoint("searchByType", p, query: query, headers: [
            "origin": "https://search.bilibili.com",
            "referer": "https://search.bilibili.com/\(searchType)?keyword=\(BiliSigner.encodeComponent(keyword))",
        ])
    }

    private func replyList(_ p: BiliParams) async throws -> JSONValue {
        guard let oid = p.id("oid"), oid > 0 else {
            throw BiliNativeError.transport("oid is required")
        }
        let replyType = p.string("type", default: "1")
        var mode = p.int("mode", default: 0)
        if p.has("next") || p.has("pagination_str") || p.bool("main", default: false) || mode > 0 {
            if mode == 0 {
                mode = p.int("sort", default: 0) + 2
            }
            var pagination = p.string("pagination_str")
            if pagination.isEmpty {
                let next = p.string("next")
                pagination = "{\"offset\":\(next.isEmpty ? "null" : next)}"
            }
            return try await client.callRaw(
                base: "api",
                path: "/x/v2/reply/wbi/main",
                method: "GET",
                query: [
                    "oid": [String(oid)],
                    "type": [replyType],
                    "pagination_str": [pagination],
                    "mode": [String(mode)],
                ],
                sign: "wbi"
            )
        }
        return try await endpoint("replyList", p, query: [
            "oid": [String(oid)],
            "type": [replyType],
            "sort": [String(p.int("sort", default: 0))],
            "pn": [String(p.int("pn", default: 1))],
            "ps": [String(p.int("ps", default: 20))],
        ])
    }

    // MARK: - Small helpers

    /// The upstream `code` field of a response.
    static func code(_ value: JSONValue) -> Int64 {
        guard case .object(let map) = value else { return -1 }
        switch map["code"] {
        case .integer(let number):
            return number
        case .number(let number):
            return Int64(number)
        default:
            return -1
        }
    }

    /// Builds a profile-shaped answer out of the card endpoint, the way the
    /// Go core does when the space info endpoint is challenged.
    static func memberInfoFromCard(mid: Int64, card: JSONValue) -> JSONValue? {
        guard code(card) == 0,
              case .object(let root) = card,
              case .object(let data) = root["data"],
              case .object(let info) = data["card"],
              let name = info["name"]?.stringValue,
              !name.isEmpty else {
            return nil
        }
        var level: JSONValue = .integer(0)
        if case .object(let levelInfo) = info["level_info"],
           let current = levelInfo["current_level"] {
            level = current
        }
        let payload: [String: JSONValue] = [
            "mid": .integer(mid),
            "name": .string(name),
            "face": info["face"] ?? .string(""),
            "sign": info["sign"] ?? .string(""),
            "level": level,
            "top_photo": .string(""),
            "fans": info["fans"] ?? .integer(0),
            "attention": info["attention"] ?? .integer(0),
        ]
        return .object([
            "code": .integer(0),
            "message": .string("0"),
            "ttl": .integer(1),
            "data": .object(payload),
        ])
    }

    /// Random base64 text, the way the Go core fills the web placeholders.
    static func randomBase64(_ count: Int) -> String {
        var bytes = [UInt8]()
        for _ in 0..<count {
            bytes.append(UInt8.random(in: 0...255))
        }
        let encoded = Data(bytes).base64EncodedString()
        return encoded.count > 2 ? String(encoded.dropLast(2)) : encoded
    }
}
