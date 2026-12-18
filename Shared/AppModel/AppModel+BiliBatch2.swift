import Foundation

/// 第二批：动态页顶部的两个分段（§7）。
enum BiliDynamicSegment: String, CaseIterable, Identifiable {
    case video
    case follow

    var id: String { rawValue }
    var title: String { self == .video ? "视频" : "关注" }
    var feedType: String { self == .video ? "video" : "all" }
}

private struct BiliEmptyData: Decodable {}

/// 消息页合并流的一条（§2.4）。
struct BiliMessageItem: Identifiable, Hashable {
    enum Kind: String { case system, reply, at, like }

    let id: String
    let kind: Kind
    let name: String
    let avatarURL: URL?
    let summary: String
    let time: Int64
    let destination: MessageDestination?
    let systemTitle: String?
    let systemBody: String?
    var isUnread: Bool
}

struct BiliMessagesState {
    var items: [BiliMessageItem] = []
    var system: BiliMessageItem?
    var unread: MessageUnread?
    var systemCursor: Int64 = 0
    var loaded = false
    var isLoading = false
    var error: String?
}

struct BiliDynamicFeedState {
    var cards: [DynamicCard] = []
    var offset = ""
    var hasMore = false
    var loaded = false
    var isLoading = false
    var isLoadingMore = false
    var error: String?
}

extension AppModel {
    // MARK: - 消息页（07）

    /// 拉齐 回复 / @ / 赞 / 系统通知 与未读计数；部分失败只用成功的那几路，
    /// 全失败且没有旧数据才进错误态（§8.1）。
    func loadBiliMessages(force: Bool = false) async {
        guard hasAccount else {
            biliMessages = BiliMessagesState()
            return
        }
        guard force || !biliMessages.loaded, !biliMessages.isLoading else { return }
        guard coreState == .ready else { return }
        let request = UUID()
        biliMessageRequest = request
        biliMessages.isLoading = true
        if !force { biliMessages.error = nil }
        defer {
            if biliMessageRequest == request {
                biliMessages.isLoading = false
                biliMessages.loaded = true
            }
        }

        async let repliesTask = try? fetchMessageReplies(cursorID: 0, cursorTime: 0)
        async let atsTask = try? fetchMessageAts(cursorID: 0, cursorTime: 0)
        async let likesTask = try? fetchMessageLikes(cursorID: 0, cursorTime: 0)
        async let systemTask = try? fetchMessageSystem(cursor: 0)
        async let unreadTask = fetchBiliMessageUnread()

        let replies = await repliesTask
        let ats = await atsTask
        let likes = await likesTask
        let system = await systemTask
        let unread = await unreadTask
        btbDebugLog("BTBDBG msg reply=\(unread?.reply ?? -9) at=\(unread?.at ?? -9) like=\(unread?.like ?? -9) recvLike=\(unread?.recvLike ?? -9) sys=\(unread?.sysMsg ?? -9) chat=\(unread?.chat ?? -9) items replies=\(replies?.items.count ?? -1) ats=\(ats?.items.count ?? -1) likes=\(likes?.items.count ?? -1) sysOK=\(system != nil)")
        guard biliMessageRequest == request, hasAccount else { return }

        let anySuccess = replies != nil || ats != nil || likes != nil || system != nil
        guard anySuccess else {
            if biliMessages.items.isEmpty && biliMessages.system == nil {
                biliMessages.error = "加载失败，请重试"
            }
            return
        }

        let replyUnread = (unread?.reply ?? 0) > 0
        let atUnread = (unread?.at ?? 0) > 0
        let likeUnread = max(unread?.like ?? 0, unread?.recvLike ?? 0) > 0
        let systemUnread = (unread?.sysMsg ?? 0) > 0

        var items: [BiliMessageItem] = []

        if let replies {
            for (index, entry) in replies.items.enumerated() {
                let content = entry.item
                let summary = Self.firstNonEmpty([
                    content?.sourceContent,
                    content?.targetReplyContent,
                    content?.rootReplyContent,
                    content?.desc,
                    content?.title,
                ])
                items.append(BiliMessageItem(
                    id: "reply-\(entry.id)",
                    kind: .reply,
                    name: entry.user?.displayName ?? "B站用户",
                    avatarURL: entry.user?.avatarURL,
                    summary: summary.isEmpty ? "回复了你的内容" : summary,
                    time: entry.replyTime ?? 0,
                    destination: content?.destination,
                    systemTitle: nil,
                    systemBody: nil,
                    isUnread: replyUnread && index == 0
                ))
            }
        }

        if let ats {
            for (index, entry) in ats.items.enumerated() {
                let content = entry.item
                let summary = Self.firstNonEmpty([
                    content?.sourceContent,
                    content?.targetReplyContent,
                    content?.desc,
                    content?.title,
                ])
                items.append(BiliMessageItem(
                    id: "at-\(entry.id)",
                    kind: .at,
                    name: entry.user?.displayName ?? "B站用户",
                    avatarURL: entry.user?.avatarURL,
                    summary: summary.isEmpty ? "在评论里提到了你" : summary,
                    time: entry.atTime ?? 0,
                    destination: content?.destination,
                    systemTitle: nil,
                    systemBody: nil,
                    isUnread: atUnread && index == 0
                ))
            }
        }

        if let likes {
            for (index, entry) in likes.items.enumerated() {
                let user = entry.primaryUser
                let content = entry.item
                let label = Self.likeLabel(content)
                let snippet = Self.truncate(Self.clean(content?.displayContent ?? ""), 14)
                var summary = "赞了你的" + label
                if !snippet.isEmpty { summary += "：" + snippet }
                items.append(BiliMessageItem(
                    id: "like-\(entry.id)",
                    kind: .like,
                    name: user?.displayName ?? "B站用户",
                    avatarURL: user?.avatarURL,
                    summary: summary,
                    time: entry.likeTime ?? 0,
                    destination: content?.destination,
                    systemTitle: nil,
                    systemBody: nil,
                    isUnread: likeUnread && index == 0
                ))
            }
        }

        items.sort { $0.time > $1.time }

        var systemItem: BiliMessageItem?
        if let system, let first = system.items.first {
            let body = Self.clean(first.bodyText)
            systemItem = BiliMessageItem(
                id: "system-\(first.id)",
                kind: .system,
                name: "系统通知",
                avatarURL: nil,
                summary: body.isEmpty ? Self.clean(first.title ?? "") : body,
                time: Self.timestamp(from: first.timeAt),
                destination: nil,
                systemTitle: Self.clean(first.title ?? ""),
                systemBody: body,
                isUnread: systemUnread
            )
            let cursors = system.items.compactMap(\.cursor)
            biliMessages.systemCursor = cursors.max() ?? system.cursorID
        }

        biliMessages.items = items
        biliMessages.system = systemItem
        biliMessages.unread = unread
        biliMessages.error = nil
    }

    private func fetchBiliMessageUnread() async -> MessageUnread? {
        guard let value = try? await core.call("msg.unread"),
              let response = try? CoreCoding.decode(UpstreamResponse<MessageUnread>.self, from: value),
              response.code == 0 else { return nil }
        let raw = (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        btbDebugLog("BTBDBG unread raw=\(raw)")
        return response.data
    }

    /// 全部标为已读：回写系统通知游标（`msg.update_cursor`）。
    func markBiliSystemRead() async -> Bool {
        guard hasAccount, biliMessages.systemCursor > 0 else { return false }
        do {
            let value = try await core.call("msg.update_cursor", params: [
                "cursor": .integer(biliMessages.systemCursor)
            ])
            let response = try CoreCoding.decode(UpstreamResponse<BiliEmptyData>.self, from: value)
            guard response.code == 0 else { return false }
            biliMessages.system?.isUnread = false
            if let unread = biliMessages.unread {
                biliMessages.unread = MessageUnread(
                    reply: unread.reply,
                    at: unread.at,
                    like: unread.like,
                    recvLike: unread.recvLike,
                    sysMsg: 0,
                    chat: unread.chat
                )
            }
            return true
        } catch {
            return false
        }
    }

    func resetBiliMessages() {
        biliMessageRequest = UUID()
        biliMessages = BiliMessagesState()
    }

    private static func firstNonEmpty(_ candidates: [String?]) -> String {
        for candidate in candidates {
            let text = clean(candidate ?? "")
            if !text.isEmpty { return text }
        }
        return ""
    }

    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func truncate(_ text: String, _ limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }

    private static func likeLabel(_ content: MessageContent?) -> String {
        guard let content else { return "内容" }
        let business = content.business?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if business.contains("评论") || business.contains("回复") { return "评论" }
        if business.contains("动态") { return "动态" }
        let label = content.businessLabel
        return label.isEmpty ? "内容" : label
    }

    private static func timestamp(from text: String?) -> Int64 {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return 0 }
        if let ts = Int64(raw) { return ts }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let date = formatter.date(from: raw) { return Int64(date.timeIntervalSince1970) }
        return 0
    }

    // MARK: - 动态两段（08 / 09）

    func biliDynamicState(_ segment: BiliDynamicSegment) -> BiliDynamicFeedState {
        segment == .video ? biliDynamicVideo : biliDynamicFollow
    }

    func loadBiliDynamic(segment: BiliDynamicSegment, force: Bool = false) async {
        guard hasAccount else {
            if segment == .video { biliDynamicVideo = BiliDynamicFeedState() }
            else { biliDynamicFollow = BiliDynamicFeedState() }
            return
        }
        let current = biliDynamicState(segment)
        guard force || !current.loaded, !current.isLoading else { return }
        guard coreState == .ready else { return }

        let request = UUID()
        if segment == .video { biliDynamicVideoRequest = request } else { biliDynamicFollowRequest = request }
        setBiliDynamic(segment) { $0.isLoading = true; $0.error = nil }
        defer {
            if currentRequest(segment) == request {
                setBiliDynamic(segment) { state in
                    state.isLoading = false
                    state.loaded = true
                }
            }
        }

        var offset = force ? "" : current.offset
        var collected: [DynamicCard] = []
        var hasMore = false
        var rounds = 0
        do {
            repeat {
                var params: [String: JSONValue] = ["type": .string(segment.feedType)]
                if !offset.isEmpty { params["offset"] = .string(offset) }
                let value = try await core.call("dynamic.feed", params: params)
                let response = try CoreCoding.decode(UpstreamResponse<DynamicFeedResult>.self, from: value)
                guard currentRequest(segment) == request else { return }
                guard response.code == 0 else {
                    throw BBCoreError.upstream(code: response.code, message: response.message ?? "动态加载失败")
                }
                let raw = response.data?.items ?? []
                let statsDigest = raw.map { item -> String in
                    let s = item.modules?.stat
                    let f = s?.forward?.count.map(String.init) ?? "nil"
                    let c = s?.comment?.count.map(String.init) ?? "nil"
                    let l = s?.like?.count.map(String.init) ?? "nil"
                    return "\(f)/\(c)/\(l)"
                }.joined(separator: ",")
                btbDebugLog("BTBDBG dyn seg=\(segment.rawValue) round=\(rounds) raw=\(raw.count) types=\(raw.map { $0.type ?? "nil" }.joined(separator: ",")) stats=\(statsDigest)")
                collected.append(contentsOf: raw.compactMap { Self.biliCard(from: $0, segment: segment) })
                offset = response.data?.offset ?? ""
                hasMore = response.data?.hasMore ?? false
                rounds += 1
            } while collected.isEmpty && hasMore && rounds < 4

            guard currentRequest(segment) == request else { return }
            var seen = Set<String>()
            let unique = collected.filter { seen.insert($0.id).inserted }
            setBiliDynamic(segment) { state in
                state.cards = unique
                state.offset = offset
                state.hasMore = hasMore
                state.error = nil
            }
        } catch {
            guard currentRequest(segment) == request else { return }
            setBiliDynamic(segment) { state in
                if state.cards.isEmpty {
                    state.error = "加载失败，请重试"
                }
            }
        }
    }

    func loadMoreBiliDynamic(segment: BiliDynamicSegment) async {
        var state = biliDynamicState(segment)
        guard hasAccount, state.hasMore, !state.isLoading, !state.isLoadingMore else { return }
        guard coreState == .ready else { return }
        let request = currentRequest(segment)
        setBiliDynamic(segment) { $0.isLoadingMore = true }
        defer {
            if currentRequest(segment) == request {
                setBiliDynamic(segment) { $0.isLoadingMore = false }
            }
        }

        var offset = state.offset
        var collected: [DynamicCard] = []
        var hasMore = state.hasMore
        var rounds = 0
        do {
            repeat {
                var params: [String: JSONValue] = ["type": .string(segment.feedType)]
                if !offset.isEmpty { params["offset"] = .string(offset) }
                let value = try await core.call("dynamic.feed", params: params)
                let response = try CoreCoding.decode(UpstreamResponse<DynamicFeedResult>.self, from: value)
                guard currentRequest(segment) == request else { return }
                guard response.code == 0 else {
                    throw BBCoreError.upstream(code: response.code, message: response.message ?? "动态加载失败")
                }
                let raw = response.data?.items ?? []
                let statsDigest = raw.map { item -> String in
                    let s = item.modules?.stat
                    let f = s?.forward?.count.map(String.init) ?? "nil"
                    let c = s?.comment?.count.map(String.init) ?? "nil"
                    let l = s?.like?.count.map(String.init) ?? "nil"
                    return "\(f)/\(c)/\(l)"
                }.joined(separator: ",")
                btbDebugLog("BTBDBG dyn seg=\(segment.rawValue) round=\(rounds) raw=\(raw.count) types=\(raw.map { $0.type ?? "nil" }.joined(separator: ",")) stats=\(statsDigest)")
                collected.append(contentsOf: raw.compactMap { Self.biliCard(from: $0, segment: segment) })
                offset = response.data?.offset ?? ""
                hasMore = response.data?.hasMore ?? false
                rounds += 1
            } while collected.isEmpty && hasMore && rounds < 4

            guard currentRequest(segment) == request else { return }
            setBiliDynamic(segment) { state in
                var seen = Set(state.cards.map(\.id))
                for card in collected where seen.insert(card.id).inserted {
                    state.cards.append(card)
                }
                state.offset = offset
                state.hasMore = hasMore
            }
        } catch {
            // 加载更多失败保留已有列表，下次触底再试。
            guard currentRequest(segment) == request else { return }
        }
    }

    private func setBiliDynamic(_ segment: BiliDynamicSegment, _ update: (inout BiliDynamicFeedState) -> Void) {
        if segment == .video {
            update(&biliDynamicVideo)
        } else {
            update(&biliDynamicFollow)
        }
    }

    private func currentRequest(_ segment: BiliDynamicSegment) -> UUID {
        segment == .video ? biliDynamicVideoRequest : biliDynamicFollowRequest
    }

    /// §8.2 过滤：AV → 卡型 A（必须有封面与 bvid）；DRAW / OPUS → 卡型 B（只在关注段）；其余跳过。
    private static func biliCard(from raw: DynamicRawItem, segment: BiliDynamicSegment) -> DynamicCard? {
        guard let card = DynamicModelParser.card(from: raw) else { return nil }
        switch card.type {
        case "DYNAMIC_TYPE_AV":
            guard let video = card.attachment.video,
                  !video.bvid.isEmpty,
                  video.coverURL != nil else { return nil }
            return card
        case "DYNAMIC_TYPE_DRAW", "DYNAMIC_TYPE_OPUS":
            guard segment == .follow else { return nil }
            let hasText = !card.opusTitle.isEmpty || !card.opusSummary.isEmpty || !card.text.isEmpty
            guard hasText || !card.attachment.pictures.isEmpty else { return nil }
            return card
        default:
            return nil
        }
    }

    // MARK: - 最常访问（§6）

    func loadBiliFrequentUPs(force: Bool = false) async {
        guard hasAccount else {
            biliFrequentUPs = []
            biliFrequentLoaded = false
            return
        }
        guard force || !biliFrequentLoaded, !biliFrequentLoading else { return }
        guard coreState == .ready else { return }
        let request = UUID()
        biliFrequentRequest = request
        biliFrequentLoading = true
        defer { if biliFrequentRequest == request { biliFrequentLoading = false } }
        do {
            let value = try await core.call("user.followings", params: [
                "pn": .number(1),
                "ps": .number(8),
                "order_type": .string("attention"),
            ])
            let response = try CoreCoding.decode(UpstreamResponse<FollowingsData>.self, from: value)
            guard biliFrequentRequest == request, hasAccount else { return }
            guard response.code == 0 else { return }
            let users = mapFollowing(response.data?.list ?? [])
            biliFrequentUPs = Array(users.prefix(8))
            biliFrequentLoaded = true
        } catch {
            guard biliFrequentRequest == request else { return }
            // 头像排失败静默隐藏，不影响动态流。
        }
    }
}
