import SwiftUI

/// 分区页（§9.3）：点分区标题的 chevron 进来。
///
/// **单列纵向大卡**（16:9 封面 + 标题 + 副行），不复用首页的两列瀑布流。
struct MobileSectionListView: View {
    let section: MobileHomeSection
    /// 从首页带过来的内容（打开那一刻的快照），避免进页面再等一次网络。
    let initialEntries: [MobileHomeEntry]

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    @State private var loader = MobileHomeSectionsModel()
    @State private var featuredWait = MobileWaitMachine()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            // 与首页一致：底部补足悬浮胶囊高 + 底距 + 安全区，最后一行不被胶囊压住。
            .padding(.bottom, Apple.Metric.contentBottomInset)
        }
        .background(Apple.bg(scheme).ignoresSafeArea())
        .scrollIndicators(.hidden)
        // 原生导航栏：系统返回 chevron + 系统大标题模式，页面里不再自绘标题和返回按钮。
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.large)
        .task(id: model.coreState) { await loadIfNeeded() }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch section {
        case .featured:
            // 精选视频 = 推荐流本身（首页读的是同一份数据）。
            loadedContent(
                entries: Array(model.videos.prefix(30)).map { MobileHomeEntry(video: $0) },
                pending: model.isLoading,
                failed: model.errorMessage != nil,
                machine: featuredWait,
                retry: { Task { await model.loadHome() } }
            )
        case .latest:
            loadedContent(
                entries: entries(loader.latest),
                pending: loader.latestPending,
                failed: loader.latestFailed,
                machine: loader.latestWait,
                retry: { Task { await loader.loadLatest(model: model) } }
            )
        case .ranking:
            loadedContent(
                entries: entries(loader.ranking),
                pending: loader.rankingPending,
                failed: loader.rankingFailed,
                machine: loader.rankingWait,
                retry: { Task { await loader.loadRanking(model: model) } }
            )
        case .follow:
            if model.hasAccount {
                loadedContent(
                    entries: entries(loader.follow),
                    pending: loader.followPending,
                    failed: loader.followFailed,
                    machine: loader.followWait,
                    retry: { Task { await loader.loadFollow(model: model) } }
                )
            } else {
                // 未登录：给一张登录引导卡（不显示空列表）。
                MobileHomeLoginPromptCard {
                    model.presentLogin()
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 40)
            }
        }
    }

    /// 首页带过来的内容优先；没有才用分区自己拉的结果。
    private func entries(_ loaded: [MobileHomeEntry]) -> [MobileHomeEntry] {
        loaded.isEmpty ? initialEntries : loaded
    }

    /// 一个分区的三段式等待 / 失败态（与首页同一套组件）。
    @ViewBuilder
    private func loadedContent(
        entries: [MobileHomeEntry],
        pending: Bool,
        failed: Bool,
        machine: MobileWaitMachine,
        retry: @escaping () -> Void
    ) -> some View {
        Group {
            switch machine.phase {
            case .failed:
                if entries.isEmpty {
                    MobileFailureState(onRetry: retry)
                        .frame(height: 120)
                } else {
                    VStack(spacing: 0) {
                        MobileFailureBanner(onRetry: retry)
                        list(entries)
                    }
                }
            case .skeleton:
                MobileHomeLargeCardSkeleton()
            case .waiting:
                Color.clear.frame(height: 120)
            case .idle:
                if entries.isEmpty {
                    Text("暂无内容")
                        .mobileHomeFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label3(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                } else {
                    list(entries)
                }
            }
        }
        .mobileWait(pending: pending, failed: failed, machine: machine)
    }

    private func list(_ entries: [MobileHomeEntry]) -> some View {
        // 卡间距 12（批 B §2.2）。
        LazyVStack(alignment: .leading, spacing: Apple.Metric.cardSpacing) {
            ForEach(entries) { entry in
                AppleLargeVideoCard(
                    video: entry.video,
                    subtitle: entry.subtitle,
                    rank: entry.rank
                )
                .prefetchCovers(entries.map(\.video), after: entry.video, lookahead: 4)
            }
        }
    }

    // MARK: 加载

    private func loadIfNeeded() async {
        switch section {
        case .featured:
            // 推荐流由 AppModel 启动时加载；这里只在空且没在加载时补一次。
            if model.videos.isEmpty, !model.isLoading, model.coreState == .ready {
                await model.loadHome()
            }
        case .latest:
            if loader.latest.isEmpty, initialEntries.isEmpty {
                await loader.loadLatest(model: model)
            }
        case .ranking:
            if loader.ranking.isEmpty, initialEntries.isEmpty {
                await loader.loadRanking(model: model)
            }
        case .follow:
            if loader.follow.isEmpty, initialEntries.isEmpty, model.hasAccount {
                await loader.loadFollow(model: model)
            }
        }
    }
}

// MARK: - 分区页大卡

/// 分区页的单列大卡（批 B §2.2）：16:9 封面 + 标题 + 副行。
/// 实现复用 `AppleLargeVideoCard`（与搜索结果、排行榜分区页同一套卡片样式）。
typealias MobileHomeLargeCard = AppleLargeVideoCard

/// 分区页骨架。
struct MobileHomeLargeCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Apple.Metric.cardSpacing) {
            ForEach(0..<3, id: \.self) { _ in
                AppleLargeCardSkeleton()
            }
        }
        .accessibilityHidden(true)
    }
}
