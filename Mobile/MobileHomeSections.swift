import SwiftUI
import Observation

// MARK: - 首页字阶

/// 首页用的苹果字阶（规格 §2）。
///
/// 规格给的字号 / 字重：hero 24 bold、hero 副行 15、section 20 bold、卡片标题 17 medium、
/// 正文 15、卡片副行 13、角标 12。
///
/// 注：主题文件里的 `Apple.Type`（字阶 spec 枚举）被 Swift 的 metatype `Apple.Type` 遮蔽，
/// 外部引用不到，所以这里自带一份首页用的字阶 + 缩放（封顶 `.xxLarge`）。
/// 合并进主题时把 `Apple.Type` 改个不冲突的名字（如 `Apple.Style`）即可共用。
enum MobileHomeType {
    struct Spec {
        let size: CGFloat
        let weight: UIFont.Weight
        let textStyle: UIFont.TextStyle
    }

    static let heroTitle = Spec(size: 24, weight: .bold, textStyle: .largeTitle)
    static let heroSubtitle = Spec(size: 15, weight: .regular, textStyle: .body)
    static let sectionTitle = Spec(size: 20, weight: .bold, textStyle: .title2)
    static let cardTitle = Spec(size: 17, weight: .medium, textStyle: .body)
    static let body = Spec(size: 15, weight: .regular, textStyle: .body)
    static let caption = Spec(size: 13, weight: .regular, textStyle: .footnote)
    static let meta = Spec(size: 12, weight: .regular, textStyle: .caption1)
}

/// 字阶落到 SwiftUI：跟随系统字号，封顶 `.xxLarge`。
struct MobileHomeFontModifier: ViewModifier {
    let spec: MobileHomeType.Spec
    @Environment(\.sizeCategory) private var sizeCategory

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: Font {
        let base = UIFont.systemFont(ofSize: spec.size, weight: spec.weight)
        let metrics = UIFontMetrics(forTextStyle: spec.textStyle)
        let scaled = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: sizeCategory.mobileHomeContentSizeCategory)
        )
        let cap = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraExtraLarge)
        )
        return Font(scaled.pointSize > cap.pointSize ? cap : scaled)
    }
}

extension ContentSizeCategory {
    var mobileHomeContentSizeCategory: UIContentSizeCategory {
        switch self {
        case .extraSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .extraLarge: return .extraLarge
        case .extraExtraExtraLarge: return .extraExtraExtraLarge
        case .extraExtraLarge: return .extraExtraLarge
        case .accessibilityMedium: return .accessibilityMedium
        case .accessibilityLarge: return .accessibilityLarge
        case .accessibilityExtraLarge: return .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge: return .accessibilityExtraExtraLarge
        @unknown default: return .large
        }
    }
}

extension View {
    /// 用首页字阶写字（规格 §2），跟随系统字号，封顶 `.xxLarge`。
    func mobileHomeFont(_ spec: MobileHomeType.Spec) -> some View {
        modifier(MobileHomeFontModifier(spec: spec))
    }
}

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

// MARK: - 分区标题行

/// 分区标题行（§5）：标题 20 bold + 紧跟标题的 chevron，整行可点。
struct MobileHomeSectionHeader: View {
    let title: String
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .mobileHomeFont(MobileHomeType.sectionTitle)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Apple.label3(scheme))
                Spacer(minLength: 0)
            }
            .frame(height: Apple.Metric.sectionTitleH)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

// MARK: - 横滑卡列

/// 横向卡列（§4 / §7）：卡宽 215、间距 14.5，右侧出血到屏边。
struct MobileHomeRail<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Apple.Metric.railGap) {
                content()
            }
            .padding(.trailing, Apple.Metric.pageMargin)
        }
        .scrollIndicators(.hidden)
        // 负边距：卡列一直铺到屏右边（参考图就是右出血，不是左右对称留白）。
        .padding(.trailing, -Apple.Metric.pageMargin)
    }
}

/// 横滑卡（§7）：16:9 缩略图（圆角 8）+ 右下时长角标 → 标题 17 medium 两行 → 副行 13。
struct MobileHomeRailCard: View {
    let entry: MobileHomeEntry

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileVideoLink(video: entry.video) {
            VStack(alignment: .leading, spacing: 0) {
                cover
                    .padding(.bottom, 8)

                Text(entry.video.title)
                    .mobileHomeFont(MobileHomeType.cardTitle)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)

                Text(entry.subtitle)
                    .mobileHomeFont(MobileHomeType.caption)
                    .foregroundStyle(Apple.label2(scheme))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .frame(width: Apple.Metric.railCardW, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(MobileHomeHeroCard.accessibilityLabel(entry))
    }

    private var cover: some View {
        ZStack(alignment: .bottomTrailing) {
            RemoteImage(url: entry.video.coverURL)
                .frame(width: Apple.Metric.railCardW, height: 121)
                .clipShape(RoundedRectangle(cornerRadius: Apple.Radius.thumb, style: .continuous))

            if !entry.video.durationText.isEmpty {
                Text(entry.video.durationText)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(4)
            }
        }
        .overlay(alignment: .topLeading) {
            if let rank = entry.rank {
                BiliRankBadge(rank: rank)
                    .padding(6)
            }
        }
    }
}

// MARK: - 分区块

/// 一个分区：标题行 + 内容（横滑卡列 / 登录引导卡 / 骨架 / 失败态）。
struct MobileHomeSectionBlock<Content: View>: View {
    let section: MobileHomeSection
    /// 这个分区当前有没有内容（决定失败时是整块失败态还是一条轻提示）。
    let hasContent: Bool
    let pending: Bool
    let failed: Bool
    let machine: MobileWaitMachine
    let onRetry: () -> Void
    let onOpen: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MobileHomeSectionHeader(title: section.title, action: onOpen)

            sectionBody
                .padding(.top, Apple.Metric.sectionGap)
        }
        .mobileWait(pending: pending, failed: failed, machine: machine)
    }

    @ViewBuilder
    private var sectionBody: some View {
        switch machine.phase {
        case .failed:
            if hasContent {
                // 已经有内容：只挂一条轻提示，不清空下面的卡片。
                VStack(spacing: 0) {
                    MobileFailureBanner(onRetry: onRetry)
                    content()
                }
            } else {
                MobileFailureState(onRetry: onRetry)
                    .frame(height: 120)
            }
        case .skeleton:
            MobileHomeRailSkeleton()
        case .waiting:
            Color.clear.frame(height: 40)
        case .idle:
            content()
        }
    }
}

/// 横滑卡的骨架（骨架期不显示空列表）。
struct MobileHomeRailSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Apple.Metric.railGap) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: Apple.Radius.thumb, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: Apple.Metric.railCardW, height: 121)
                        SkeletonBar(width: 180, height: 13)
                        SkeletonBar(width: 110, height: 11)
                    }
                }
            }
            .padding(.trailing, Apple.Metric.pageMargin)
        }
        .scrollIndicators(.hidden)
        .padding(.trailing, -Apple.Metric.pageMargin)
        .accessibilityHidden(true)
    }
}

// MARK: - 未登录的「关注更新」引导卡

/// 「关注更新」未登录时的登录引导卡（§9.4）：215×121、圆角 8、`cardInset` 底。
struct MobileHomeLoginPromptCard: View {
    let onLogin: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 8) {
            Text("登录后查看关注 UP 的更新")
                .mobileHomeFont(MobileHomeType.body)
                .foregroundStyle(Apple.label2(scheme))
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Button(action: onLogin) {
                Text("登录")
                    .mobileHomeFont(MobileHomeType.caption)
                    .foregroundStyle(Apple.accent(scheme))
                    .frame(width: 52, height: 30)
                    .background(Apple.accentSoft(scheme), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("登录")
        }
        .frame(width: Apple.Metric.railCardW, height: 121)
        .background(Apple.cardInset(scheme), in: RoundedRectangle(cornerRadius: Apple.Radius.thumb, style: .continuous))
    }
}
