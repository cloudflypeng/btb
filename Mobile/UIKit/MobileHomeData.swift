import Foundation
import Observation
import UIKit

// MARK: - 分区定义

/// 首页的四个分区（设计规格 §9.2）。
///
/// 顺序即页面顺序：精选视频 → 最新视频 → 热门排行榜 → 关注更新。
enum MobileHomeSection: String, CaseIterable, Identifiable, Hashable {
    case featured
    case latest
    case ranking
    case follow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .featured: return "精选视频"
        case .latest: return "最新视频"
        case .ranking: return "热门排行榜"
        case .follow: return "关注更新"
        }
    }
}

/// 分区页的跳转参数：分区 + 打开那一刻的内容（避免进页面再等一次网络）。
struct MobileHomeSectionRoute: Hashable {
    let section: MobileHomeSection
    let entries: [MobileHomeEntry]
}

// MARK: - 卡片条目

/// 首页卡片条目：视频本体 + 这一行要显示的播放量文案 + 榜单名次（可选）。
struct MobileHomeEntry: Identifiable, Hashable {
    let id: String
    let video: VideoItem
    let viewText: String
    let rank: Int?

    init(video: VideoItem, viewText: String? = nil, rank: Int? = nil) {
        self.id = video.bvid
        self.video = video
        self.viewText = viewText ?? video.viewText
        self.rank = rank
    }

    /// 副行：「UP 名 · 播放量」。
    var subtitle: String {
        let owner = video.ownerName.isEmpty ? "未知 UP 主" : video.ownerName
        return viewText.isEmpty ? owner : "\(owner) · \(viewText)"
    }
}

// MARK: - 数据加载

/// 首页各分区的数据与等待状态。
///
/// 每个分区一份独立的请求 + 一份独立的三段式等待状态机（`MobileWaitMachine`）：
/// 某个分区失败只会让那个分区显示失败态，不会把整页拖下去，也不会清空别的分区的内容。
@MainActor
@Observable
final class MobileHomeSectionsModel {
    // MARK: 内容

    /// 「最新视频」：推荐流的最新一档（第二页）。
    var latest: [MobileHomeEntry] = []
    /// 「热门排行榜」：榜单前 10（同时供 hero 卡用）。
    var ranking: [MobileHomeEntry] = []
    /// 「关注更新」：关注的 UP 主更新的视频。
    var follow: [MobileHomeEntry] = []
    /// hero 轮播：特别关注 UP 主的新投稿（未登录或没有特别关注时为空，页面回落到普通推荐）。
    var heroAttention: [MobileHomeEntry] = []

    // MARK: 等待状态

    var latestPending = false
    var latestFailed = false
    var rankingPending = false
    var rankingFailed = false
    var followPending = false
    var followFailed = false

    let latestWait = MobileWaitMachine()
    let rankingWait = MobileWaitMachine()
    let followWait = MobileWaitMachine()

    /// 首页是否已经拉过一次「最新视频」（避免每次进首页都翻页）。
    private var didLoadLatest = false
    /// 三个分区是否已经拉过一次（首页来回切时不重复请求）。
    private var didLoadAll = false

    // MARK: 加载

    /// 首页出现时把三个独立分区拉起来（精选视频直接读推荐流 `model.videos`）。
    func loadAll(model: AppModel) async {
        guard !didLoadAll else { return }
        // 内核还没起来时请求必然失败：等核心就绪后再拉。
        guard model.coreState == .ready else { return }
        didLoadAll = true
        await loadRanking(model: model)
        await loadLatest(model: model)
        await loadFollow(model: model)
        await loadHeroAttention(model: model)
    }

    /// hero 用：特别关注（tag -10）的 UP 主最新投稿。
    ///
    /// 未登录或没有特别关注时为空，hero 回落成一条普通推荐视频。
    func loadHeroAttention(model: AppModel) async {
        guard model.coreState == .ready, model.hasAccount else {
            heroAttention = []
            return
        }
        do {
            heroAttention = try await model.fetchAttentionUpdates()
        } catch {
            heroAttention = []
        }
    }

    /// 热门榜：`video.rank`。榜单同时是 hero 卡的来源。
    func loadRanking(model: AppModel) async {
        guard model.coreState == .ready else { return }
        rankingPending = true
        rankingFailed = false
        do {
            let items = try await model.fetchHomeRanking()
            ranking = items.prefix(10).enumerated().map { index, video in
                MobileHomeEntry(video: video, rank: index + 1)
            }
        } catch {
            // 榜单拿不到时 hero 整块不显示，页面照常往下走。
            rankingFailed = true
        }
        rankingPending = false
    }

    /// 最新视频：推荐流的最新一档（第二页 `video.recommend`）。
    func loadLatest(model: AppModel) async {
        guard model.coreState == .ready else { return }
        latestPending = true
        latestFailed = false

        // 等推荐流第一页先落地，否则翻页请求会被 `loadHomeMore` 直接挡掉。
        let deadline = Date().addingTimeInterval(MobileWaitState.timeout)
        while model.isLoading, Date() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }

        let start = model.videos.count
        await model.loadHomeMore()
        let appended = Array(model.videos.dropFirst(start))
        if appended.isEmpty {
            // 没有第二页（缓存态 / 没有更多）：退回按发布时间取最新的一条。
            let newest = model.videos
                .filter { $0.publishedAt != nil }
                .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
            latest = newest.prefix(8).map { MobileHomeEntry(video: $0) }
        } else {
            latest = appended.prefix(8).map { MobileHomeEntry(video: $0) }
        }
        latestFailed = model.homePager.failed
        latestPending = false
        didLoadLatest = true
    }

    /// 关注更新：未登录不请求（分区显示登录引导卡）；登录后拉关注的 UP 主的视频动态。
    func loadFollow(model: AppModel) async {
        guard model.coreState == .ready else { return }
        guard model.hasAccount else {
            follow = []
            followPending = false
            followFailed = false
            return
        }
        followPending = true
        followFailed = false
        do {
            let items = try await model.fetchHomeFollowUpdates()
            follow = items.prefix(10).map { MobileHomeEntry(video: $0.video, viewText: $0.playText) }
        } catch {
            followFailed = true
        }
        followPending = false
    }

    /// 下拉刷新：推荐流 + 榜单 + 最新 + 关注一起重拉。
    func refresh(model: AppModel) async {
        didLoadLatest = false
        await model.refreshHome()
        await loadRanking(model: model)
        await loadLatest(model: model)
        await loadFollow(model: model)
        await loadHeroAttention(model: model)
    }

    /// 单个分区重试。
    func retry(_ section: MobileHomeSection, model: AppModel) async {
        switch section {
        case .featured:
            await model.loadHome()
        case .latest:
            await loadLatest(model: model)
        case .ranking:
            await loadRanking(model: model)
        case .follow:
            await loadFollow(model: model)
        }
    }
}

// MARK: - AppModel 的只读拉取（首页专用，不写进 `videos`）

extension AppModel {
    /// 首页「热门排行榜」用的榜单（`video.rank`）。
    ///
    /// 不复用 `loadRanking`：那个会把结果写进 `videos`，把推荐流顶掉。
    func fetchHomeRanking() async throws -> [VideoItem] {
        let value = try await core.call("video.rank", params: [
            "rid": .number(0),
            "type": .string("all"),
        ])
        let response = try CoreCoding.decode(UpstreamResponse<HotData>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        return (response.data?.list ?? []).compactMap(VideoItem.init(hot:))
    }

    /// 首页 hero：特别关注 UP 主的新投稿。
    ///
    /// 特别关注名单走 `user.follow_tag_members`（tag -10），再从关注动态里筛出这些 UP 主的投稿。
    func fetchAttentionUpdates() async throws -> [MobileHomeEntry] {
        let specials = await specialFollowMidsForBadges()
        guard !specials.isEmpty else { return [] }
        let value = try await core.call("dynamic.feed", params: ["type": .string("video")])
        let response = try CoreCoding.decode(UpstreamResponse<DynamicFeedResult>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        var result: [MobileHomeEntry] = []
        var seen = Set<String>()
        for item in response.data?.items ?? [] {
            guard let card = DynamicModelParser.card(from: item),
                  let attachment = card.attachment.video,
                  let mid = card.author.mid,
                  specials.contains(mid),
                  seen.insert(attachment.bvid).inserted else { continue }
            let video = VideoItem(
                dynamicVideo: attachment,
                ownerName: card.author.name,
                ownerFaceURL: card.author.avatarURL,
                ownerMid: mid
            )
            result.append(MobileHomeEntry(video: video, viewText: attachment.playText))
            if result.count >= 8 { break }
        }
        return result
    }

    /// 首页「关注更新」：关注的 UP 主的视频动态（`dynamic.feed` type=video）。
    func fetchHomeFollowUpdates() async throws -> [(video: VideoItem, playText: String)] {
        let value = try await core.call("dynamic.feed", params: ["type": .string("video")])
        let response = try CoreCoding.decode(UpstreamResponse<DynamicFeedResult>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        var result: [(video: VideoItem, playText: String)] = []
        var seen = Set<String>()
        for item in response.data?.items ?? [] {
            guard let card = DynamicModelParser.card(from: item),
                  let attachment = card.attachment.video,
                  seen.insert(attachment.bvid).inserted else { continue }
            let video = VideoItem(
                dynamicVideo: attachment,
                ownerName: card.author.name,
                ownerFaceURL: card.author.avatarURL,
                ownerMid: card.author.mid
            )
            result.append((video, attachment.playText))
            if result.count >= 10 { break }
        }
        return result
    }
}

/// 首页 hero 卡的无障碍文案（原来挂在 SwiftUI 的 `MobileHomeHeroCard` 上）。
enum MobileHomeHeroCard {
    static func accessibilityLabel(_ entry: MobileHomeEntry) -> String {
        var parts = [entry.video.title, entry.subtitle]
        let duration = MobileFormat.durationText(entry.video.durationText)
        if !duration.isEmpty { parts.append("时长 \(duration)") }
        return parts.joined(separator: "，")
    }
}
