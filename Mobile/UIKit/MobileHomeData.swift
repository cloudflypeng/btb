import Foundation
import Observation
import UIKit

// MARK: - 分区定义

/// 首页的三个分区（设计规格 §9.2 重做版）。
///
/// 顺序即页面顺序：推荐视频 → 热门视频 → 订阅更新。
enum MobileHomeSection: String, CaseIterable, Identifiable, Hashable {
    case recommend
    case hot
    case follow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recommend: return "推荐视频"
        case .hot: return "热门视频"
        case .follow: return "订阅更新"
        }
    }

    /// 货架卡的形态：热门视频带序号徽章 + 「UP 名 · 播放量」。
    var shelfStyle: ShelfStyle {
        switch self {
        case .recommend, .follow: return .standard
        case .hot: return .ranked
        }
    }

    /// 分区页列表行是否带播放量。
    var listShowsViewCount: Bool {
        self == .hot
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

// MARK: - 首页货架数据

/// 首页三个分区的内容与等待状态。
///
/// 每个分区一份独立请求，某个分区失败不会把整页拖下去。
@MainActor
@Observable
final class MobileHomeShelfModel {
    // MARK: 内容

    /// hero 轮播：特别关注 UP 主的新投稿（未登录 / 没有特别关注时为空 → 回落普通推荐）。
    var hero: [MobileHomeEntry] = []
    /// 推荐视频（推荐流第一页）。
    var recommend: [MobileHomeEntry] = []
    /// 热门视频（`video.hot` 综合热门，按播放量降序）。
    var hot: [MobileHomeEntry] = []
    /// 订阅更新（关注动态里的视频投稿）。
    var follow: [MobileHomeEntry] = []

    // MARK: 等待状态

    var hotPending = false
    var hotFailed = false
    var followPending = false
    var followFailed = false

    private var didLoadAll = false

    // MARK: 加载

    /// 三个分区 + hero 一起拉起来（只触发一次）。
    func loadAll(model: AppModel) async {
        guard !didLoadAll else { return }
        guard model.coreState == .ready else { return }
        didLoadAll = true
        await loadHero(model: model)
        await loadHot(model: model)
        await loadFollow(model: model)
        applyRecommend(model: model)
    }

    /// 推荐视频直接读推荐流第一页。
    func applyRecommend(model: AppModel) {
        recommend = Array(model.videos.prefix(10)).map { MobileHomeEntry(video: $0) }
        if hero.isEmpty {
            hero = Self.heroFill(special: [], recommend: recommend)
        }
        applyHeroTestSeedIfNeeded()
    }

    /// hero：特别关注（tag -10）的 UP 主最新投稿；没有就回落到一条普通推荐。
    func loadHero(model: AppModel) async {
        guard model.coreState == .ready, model.hasAccount else {
            hero = Self.heroFill(special: [], recommend: recommend)
            applyHeroTestSeedIfNeeded()
            return
        }
        do {
            let items = try await model.fetchHomeAttentionUpdates()
            hero = Self.heroFill(special: items, recommend: recommend)
        } catch {
            hero = Self.heroFill(special: [], recommend: recommend)
        }
        applyHeroTestSeedIfNeeded()
    }

    /// hero 最多 8 张：特别关注优先（按时间倒序），不足 8 张用推荐按顺序补齐，同一视频只出现一次。
    static let heroMaxCount = 8
    static func heroFill(special: [MobileHomeEntry], recommend: [MobileHomeEntry]) -> [MobileHomeEntry] {
        var seen = Set<String>()
        var result: [MobileHomeEntry] = []
        for entry in special + recommend where result.count < heroMaxCount {
            guard !seen.contains(entry.id) else { continue }
            seen.insert(entry.id)
            result.append(entry)
        }
        return result
    }

    /// UI 自测用：启动参数 `-uiTestHeroPages N` 或环境变量
    /// `BTB_UI_TEST_HERO_PAGES=N` 时给 hero 补到 N 页，用来在没有多条特别
    /// 关注更新时验证轮播的分页点与切页。只有显式给出这个开关才会生效，
    /// 正式包不设置就完全不触发。
    private func applyHeroTestSeedIfNeeded() {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        let args = ProcessInfo.processInfo.arguments
        var pages = env["BTB_UI_TEST_HERO_PAGES"].flatMap(Int.init)
        if pages == nil, let index = args.firstIndex(of: "-uiTestHeroPages"), index + 1 < args.count {
            pages = Int(args[index + 1])
        }
        guard let pages, pages > 1 else { return }
        // 按视频去重：hero 本身就是推荐的第一条，直接补前缀会把同一个视频
        // 塞进两页，集合视图的重复 item id 会直接崩。去重后不足 N 条就只给
        // 实际条数，不硬塞。
        var seen = Set(hero.map(\.id))
        var extra: [MobileHomeEntry] = []
        for entry in recommend where extra.count + hero.count < pages {
            guard !seen.contains(entry.id) else { continue }
            seen.insert(entry.id)
            extra.append(entry)
        }
        hero.append(contentsOf: extra)
        #endif
    }

    /// 热门视频：`video.hot` 第一页，按播放量降序，前 3 名带序号。
    func loadHot(model: AppModel) async {
        guard model.coreState == .ready else { return }
        hotPending = true
        hotFailed = false
        defer { hotPending = false }
        do {
            let items = try await model.fetchHomeHotPage(page: 1)
            hot = Self.ranked(items)
        } catch {
            hotFailed = true
        }
    }

    /// 订阅更新：关注动态里的视频投稿（未登录不请求，页面显示登录引导卡）。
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
        defer { followPending = false }
        do {
            let page = try await model.fetchHomeFollowPage(offset: nil)
            follow = page.items.prefix(10).map { MobileHomeEntry(video: $0.video, viewText: $0.playText) }
        } catch {
            followFailed = true
        }
    }

    /// 下拉刷新。
    func refresh(model: AppModel) async {
        didLoadAll = false
        await model.refreshHome()
        applyRecommend(model: model)
        await loadHero(model: model)
        await loadHot(model: model)
        await loadFollow(model: model)
    }

    /// 单个分区重试。
    func retry(_ section: MobileHomeSection, model: AppModel) async {
        switch section {
        case .recommend:
            await model.loadHome()
            applyRecommend(model: model)
        case .hot:
            await loadHot(model: model)
        case .follow:
            await loadFollow(model: model)
        }
    }

    /// 热门视频排序：播放量降序，并给出名次。
    static func ranked(_ items: [VideoItem]) -> [MobileHomeEntry] {
        let sorted = items.sorted { $0.viewCount > $1.viewCount }
        return sorted.enumerated().map { index, video in
            MobileHomeEntry(video: video, rank: index + 1)
        }
    }
}

// MARK: - AppModel 的只读拉取（首页 / 分区页专用）

extension AppModel {
    /// 热门视频翻页：`video.hot`（综合热门，支持 pn / ps 分页）。
    func fetchHomeHotPage(page: Int, pageSize: Int = 20) async throws -> [VideoItem] {
        let value = try await core.coalescedCall("video.hot", params: [
            "pn": .number(Double(page)),
            "ps": .number(Double(pageSize)),
        ])
        let response = try CoreCoding.decode(UpstreamResponse<HotData>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        return (response.data?.list ?? []).compactMap(VideoItem.init(hot:))
    }

    /// 推荐流翻页：`video.recommend`（fresh_idx 分页）。
    func fetchHomeRecommendPage(index: Int, pageSize: Int = 20) async throws -> [VideoItem] {
        let value = try await core.coalescedCall("video.recommend", params: [
            "ps": .number(Double(pageSize)),
            "desktop": .bool(true),
            "fresh_idx": .number(Double(index)),
        ])
        let response = try CoreCoding.decode(UpstreamResponse<RecommendData>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        return (response.data?.item ?? []).compactMap(VideoItem.init(hot:))
    }

    /// 订阅更新翻页：`dynamic.feed`（type=video，带 offset 游标）。
    ///
    /// 关注动态接口用 `offset` 游标翻页，不是页码；返回里带下一段的 offset。
    func fetchHomeFollowPage(offset: String?) async throws -> MobileHomeFollowPage {
        var params: [String: JSONValue] = ["type": .string("video")]
        if let offset, !offset.isEmpty {
            params["offset"] = .string(offset)
        }
        let value = try await core.coalescedCall("dynamic.feed", params: params)
        let response = try CoreCoding.decode(UpstreamResponse<DynamicFeedResult>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        var items: [(video: VideoItem, playText: String)] = []
        var seen = Set<String>()
        for item in response.data?.items ?? [] {
            guard let card = DynamicModelParser.card(from: item),
                  let attachment = card.attachment.video,
                  seen.insert(attachment.bvid).inserted else { continue }
            let video = VideoItem(
                dynamicVideo: attachment,
                ownerName: card.author.name,
                ownerFaceURL: card.author.avatarURL,
                ownerMid: card.author.mid,
                publishedAt: card.author.pubTs > 0
                    ? Date(timeIntervalSince1970: Double(card.author.pubTs))
                    : nil
            )
            items.append((video, attachment.playText))
        }
        return MobileHomeFollowPage(
            items: items,
            offset: response.data?.offset,
            hasMore: response.data?.hasMore ?? !items.isEmpty
        )
    }

    /// hero 用：特别关注 UP 主的新投稿。
    ///
    /// 特别关注名单走 `user.follow_tag_members`（tag -10），再从关注动态里筛出这些 UP 主的投稿。
    func fetchHomeAttentionUpdates() async throws -> [MobileHomeEntry] {
        let ordered = await specialFollowOrderedMids()
        guard !ordered.isEmpty else { return [] }

        // 一张 hero = 一位特别关注 UP 主的最新投稿（规格 §7.1）。
        // 并发取前 6 位，各取最新一条；保持特别关注的原始顺序。
        let mids = Array(ordered.prefix(6))
        var collected: [(Int64, MobileHomeEntry)] = []
        await withTaskGroup(of: (Int64, MobileHomeEntry)?.self) { group in
            for mid in mids {
                group.addTask { [weak self] in
                    guard let self else { return nil }
                    guard let videos = try? await self.fetchUPVideos(mid: mid, page: 1),
                          let video = videos.first else { return nil }
                    return (mid, MobileHomeEntry(video: video))
                }
            }
            for await value in group {
                if let value { collected.append(value) }
            }
        }
        let order = Dictionary(uniqueKeysWithValues: mids.enumerated().map { ($1, $0) })
        return collected
            .sorted { (order[$0.0] ?? 0) < (order[$1.0] ?? 0) }
            .map { $0.1 }
    }
}

/// 关注动态的一页（游标翻页）。
struct MobileHomeFollowPage {
    let items: [(video: VideoItem, playText: String)]
    let offset: String?
    let hasMore: Bool
}

// MARK: - 分区页翻页器

/// 分区二级页的翻页器：三个分区各自的数据源都能滚到底。
@MainActor
final class MobileHomeSectionPager {
    let section: MobileHomeSection
    private(set) var entries: [MobileHomeEntry] = []
    private(set) var isLoading = false
    private(set) var hasMore = true
    private(set) var failed = false

    private var hotPage = 1
    private var recommendIndex = 0
    private var followOffset: String?

    init(section: MobileHomeSection) {
        self.section = section
    }

    /// 首屏：用首页已经拿到的内容打底（避免再等一次网络）。
    ///
    /// 首页已经拉过第一页，所以对应的游标往后挪一格。
    func seed(_ entries: [MobileHomeEntry]) {
        guard self.entries.isEmpty, !entries.isEmpty else { return }
        self.entries = entries
        switch section {
        case .recommend: recommendIndex = 1
        case .hot: hotPage = 2
        case .follow: break
        }
    }

    /// 加载下一页。
    func loadMore(model: AppModel) async {
        guard !isLoading, hasMore, model.coreState == .ready else { return }
        if section == .follow, !model.hasAccount {
            hasMore = false
            return
        }
        isLoading = true
        failed = false
        defer { isLoading = false }
        do {
            switch section {
            case .recommend:
                let items = try await model.fetchHomeRecommendPage(index: recommendIndex)
                recommendIndex += 1
                if items.isEmpty {
                    hasMore = false
                } else {
                    append(items.map { MobileHomeEntry(video: $0) })
                }
            case .hot:
                let items = try await model.fetchHomeHotPage(page: hotPage)
                hotPage += 1
                if items.isEmpty {
                    hasMore = false
                } else {
                    append(MobileHomeShelfModel.ranked(items).map { entry in
                        MobileHomeEntry(video: entry.video, viewText: entry.viewText, rank: nil)
                    })
                }
            case .follow:
                let page = try await model.fetchHomeFollowPage(offset: followOffset)
                if page.items.isEmpty {
                    hasMore = false
                } else {
                    append(page.items.map { MobileHomeEntry(video: $0.video, viewText: $0.playText) })
                }
                followOffset = page.offset
                if page.hasMore == false { hasMore = false }
            }
        } catch {
            failed = true
        }
    }

    private func append(_ new: [MobileHomeEntry]) {
        var seen = Set(entries.map(\.id))
        for entry in new where seen.insert(entry.id).inserted {
            entries.append(entry)
        }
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
