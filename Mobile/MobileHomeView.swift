import SwiftUI

/// 首页（设计规格 §9.2，批 A 首页新结构）：
///
/// 顶栏（头像 + 搜索条）→ hero 卡（今日热门第 1 名，拿不到整块不显示）→
/// 四个分区（精选视频 / 最新视频 / 热门排行榜 / 关注更新），
/// 每个分区一行「标题 + chevron」+ 一条横向卡列。
///
/// 顶部原来的「推荐 / 热门」两个 tab 已去掉：热门的内容变成「热门排行榜」分区。
struct MobileHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(MobileRouter.self) private var router

    @State private var showSearch = false
    /// 各分区自己的数据与三段式等待状态机（失败只影响那一个分区）。
    @State private var sections = MobileHomeSectionsModel()
    /// 「精选视频」直接读推荐流，等待状态跟着 `model.isLoading / errorMessage`。
    @State private var featuredWait = MobileWaitMachine()
    /// 分区页跳转。
    @State private var route: MobileHomeSectionRoute?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            scroll
        }
        .background(Apple.bg(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showSearch) {
            MobileSearchView()
        }
        .navigationDestination(item: $route) { route in
            MobileSectionListView(section: route.section, initialEntries: route.entries)
        }
        .mobileOfflineBanner()
        .task(id: model.coreState) {
            // 核心就绪才拉分区（内核没起来时请求必然失败）。
            guard model.coreState == .ready else { return }
            await sections.loadAll(model: model)
        }
    }

    // MARK: 顶栏（头像 34 + 搜索条）

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                if model.activeAccount != nil {
                    router.selectedTab = .profile
                } else {
                    model.presentLogin()
                }
            } label: {
                avatar
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.activeAccount != nil ? "我的主页" : "登录")

            MobileHomeSearchBar(text: "搜索视频、番剧或up主") {
                showSearch = true
            }
        }
        .padding(.leading, Apple.Metric.pageMargin)
        .padding(.trailing, Apple.Metric.pageMargin)
        .frame(height: 46)
    }

    @ViewBuilder
    private var avatar: some View {
        if let url = model.activeAccount?.avatarURL {
            BtbAvatar(url: url, size: 34)
        } else {
            Circle()
                .fill(Apple.cardInset(scheme))
                .frame(width: 34, height: 34)
                .overlay {
                    Image(systemName: "person")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Apple.label3(scheme))
                }
        }
    }

    // MARK: 滚动内容

    private var scroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Apple.Metric.blockGap) {
                Color.clear
                    .frame(height: 0)
                    .id("home.top")

                // Hero = 今日热门第 1 名。榜单没拿到就整块不显示。
                if let hero = sections.ranking.first {
                    MobileHomeHeroCard(entry: hero)
                }

                featuredSection
                latestSection
                rankingSection
                followSection
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            // 底部留出悬浮胶囊的高度、它的下边距和系统安全区，
            // 最后一行内容不会被胶囊压住。
            .padding(.bottom, Apple.Metric.contentBottomInset)
        }
        .scrollIndicators(.hidden)
        // 下拉刷新：只在列表最顶端触发（系统行为）。
        .refreshable {
            await sections.refresh(model: model)
            // 刷新完成：一次 success 触感（不叠加）。
            MobileHaptics.refreshComplete()
        }
        .tint(Apple.accent(scheme))
    }

    // MARK: 分区

    /// 精选视频：推荐流前 8 条。
    private var featuredSection: some View {
        MobileHomeSectionBlock(
            section: .featured,
            hasContent: !featuredEntries.isEmpty,
            pending: model.isLoading,
            failed: model.errorMessage != nil,
            machine: featuredWait,
            onRetry: { Task { await model.loadHome() } },
            onOpen: { open(.featured, entries: featuredEntries) }
        ) {
            rail(featuredEntries)
        }
    }

    /// 最新视频：推荐流的最新一档。
    private var latestSection: some View {
        MobileHomeSectionBlock(
            section: .latest,
            hasContent: !sections.latest.isEmpty,
            pending: sections.latestPending,
            failed: sections.latestFailed,
            machine: sections.latestWait,
            onRetry: { Task { await sections.loadLatest(model: model) } },
            onOpen: { open(.latest, entries: sections.latest) }
        ) {
            rail(sections.latest)
        }
    }

    /// 热门排行榜：榜单前 10（卡上带名次徽章，复用 `BiliRankBadge`）。
    private var rankingSection: some View {
        MobileHomeSectionBlock(
            section: .ranking,
            hasContent: !sections.ranking.isEmpty,
            pending: sections.rankingPending,
            failed: sections.rankingFailed,
            machine: sections.rankingWait,
            onRetry: { Task { await sections.loadRanking(model: model) } },
            onOpen: { open(.ranking, entries: sections.ranking) }
        ) {
            rail(sections.ranking)
        }
    }

    /// 关注更新：未登录是登录引导卡，登录后是关注 UP 的更新。
    private var followSection: some View {
        MobileHomeSectionBlock(
            section: .follow,
            hasContent: true,
            pending: model.hasAccount ? sections.followPending : false,
            failed: model.hasAccount ? sections.followFailed : false,
            machine: sections.followWait,
            onRetry: { Task { await sections.loadFollow(model: model) } },
            onOpen: { open(.follow, entries: sections.follow) }
        ) {
            if model.hasAccount {
                rail(sections.follow)
            } else {
                // 未登录：登录引导卡是横滑卡列里的第一张卡（固定宽 215，不撑满整行）。
                MobileHomeRail {
                    MobileHomeLoginPromptCard {
                        model.presentLogin()
                    }
                }
            }
        }
    }

    // MARK: 数据

    /// 精选视频 = 推荐流前 8 条。
    private var featuredEntries: [MobileHomeEntry] {
        Array(model.videos.prefix(8)).map { MobileHomeEntry(video: $0) }
    }

    /// 一条横向卡列；没有内容时给一行轻提示（不显示骨架、不显示空列表）。
    @ViewBuilder
    private func rail(_ entries: [MobileHomeEntry]) -> some View {
        if entries.isEmpty {
            Text("暂无内容")
                .mobileHomeFont(Apple.Typeface.caption)
                .foregroundStyle(Apple.label3(scheme))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
        } else {
            // 横滑卡列：批次 B 拥有卡列布局（宽度 / 间距 / 出血），这里只提供内容。
            MobileHomeRail {
                ForEach(entries) { entry in
                    MobileHomeRailCard(entry: entry)
                        .prefetchCovers(entries.map(\.video), after: entry.video, lookahead: 4)
                }
            }
        }
    }

    private func open(_ section: MobileHomeSection, entries: [MobileHomeEntry]) {
        route = MobileHomeSectionRoute(section: section, entries: entries)
    }
}

// MARK: - 搜索条（系统 UISearchBar：样式与占位符行为都用系统的，不自绘一个像的）

/// 顶部搜索条：系统 `UISearchBar`（minimal 样式）+ 占位文案，整条可点进搜索页。
struct MobileHomeSearchBar: View {
    let text: String
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MobileSystemSearchBar(placeholder: text, onTap: action)
            .frame(height: 36)
            .background(Apple.cardInset(scheme), in: RoundedRectangle(cornerRadius: Apple.Radius.searchBar, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Apple.Radius.searchBar, style: .continuous))
            .accessibilityLabel("搜索")
    }
}

/// 系统搜索栏（`UISearchBar`，minimal 样式）：只用作入口展示，点击回到搜索页。
struct MobileSystemSearchBar: UIViewRepresentable {
    let placeholder: String
    let onTap: () -> Void

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar(frame: .zero)
        bar.searchBarStyle = .minimal
        bar.placeholder = placeholder
        bar.isUserInteractionEnabled = true
        bar.delegate = context.coordinator
        bar.searchTextField.backgroundColor = .clear
        bar.searchTextField.textColor = UIColor.label
        bar.searchTextField.leftView?.tintColor = UIColor.secondaryLabel
        return bar
    }

    func updateUIView(_ uiView: UISearchBar, context: Context) {
        uiView.placeholder = placeholder
    }

    func makeCoordinator() -> Coordinator { Coordinator(onTap: onTap) }

    final class Coordinator: NSObject, UISearchBarDelegate {
        let onTap: () -> Void
        init(onTap: @escaping () -> Void) { self.onTap = onTap }

        func searchBarShouldBeginEditing(_ searchBar: UISearchBar) -> Bool {
            onTap()
            return false
        }

        func searchBar(_ searchBar: UISearchBar, didChangeText text: String) {
            if !text.isEmpty { onTap() }
        }
    }
}

/// 可输入的系统搜索栏（`UISearchBar`）：放大镜、聚焦态、清除按钮都是系统的，
/// 不自绘长得像的输入框（批 B §2.3 / §12 通则「原生控件优先」）。
struct MobileEditableSearchBar: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    /// 回车提交。
    var onSubmit: () -> Void

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar(frame: .zero)
        bar.searchBarStyle = .minimal
        bar.placeholder = placeholder
        bar.delegate = context.coordinator
        bar.searchTextField.backgroundColor = .clear
        bar.searchTextField.textColor = UIColor.label
        bar.searchTextField.leftView?.tintColor = UIColor.secondaryLabel
        bar.searchTextField.returnKeyType = .search
        bar.autocapitalizationType = .none
        bar.autocorrectionType = .no
        return bar
    }

    func updateUIView(_ uiView: UISearchBar, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UISearchBarDelegate {
        let parent: MobileEditableSearchBar
        init(_ parent: MobileEditableSearchBar) { self.parent = parent }

        func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
            parent.text = searchText
        }

        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            searchBar.resignFirstResponder()
            parent.onSubmit()
        }
    }
}

// MARK: - 搜索圆条（§3 / §5）：高 34、圆角 17、白底 + 1pt fieldBorder，放大镜 16 + 占位 14 ink3。
struct BiliSearchPill: View {
    let text: String
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Bili.ink3(scheme))
                Text(text)
                    .font(.system(size: 14))
                    .foregroundStyle(Bili.ink3(scheme))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .frame(height: 34)
            .background(Bili.canvas(scheme), in: Capsule())
            .overlay {
                Capsule().strokeBorder(Bili.fieldBorder(scheme), lineWidth: 1)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("搜索")
    }
}

// MARK: - 旧版单列卡片（动态页仍在用，保留）

struct MobileFeedCard: View {
    let video: VideoItem

    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model

    var body: some View {
        MobileVideoLink(video: video) {
            VStack(alignment: .leading, spacing: 10) {
                cover
                VStack(alignment: .leading, spacing: 10) {
                    Text(video.title)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(AppTheme.text(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    metadata
                }
                .padding(.horizontal, 14)
            }
            .contentShape(Rectangle())
        }
    }

    private var cover: some View {
        RemoteImage(url: video.coverURL)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .resumeProgress(for: video.bvid)
            .overlay(alignment: .bottomTrailing) {
                if !video.durationText.isEmpty {
                    Text(video.durationText)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(height: 19)
                        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .padding(8)
                }
            }
    }

    private var metadata: some View {
        HStack(spacing: 6) {
            AvatarView(url: video.ownerFaceURL, size: 22)
            Text(video.ownerName)
                .lineLimit(1)
            if !video.viewText.isEmpty {
                Text("· \(video.viewText)次观看")
                    .lineLimit(1)
            }
            if !video.publishedAgoText.isEmpty {
                Text("· \(video.publishedAgoText)")
                    .lineLimit(1)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(AppTheme.secondary(scheme))
    }
}

struct MobileFeedSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // C7: same metrics as MobileFeedCard, so the swap never shifts the list.
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(AppTheme.surface(scheme))
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
            VStack(alignment: .leading, spacing: 10) {
                SkeletonBar(height: 15)
                SkeletonBar(width: 210, height: 15)
                HStack(spacing: 6) {
                    Circle()
                        .fill(AppTheme.surface(scheme))
                        .frame(width: 22, height: 22)
                    SkeletonBar(width: 130, height: 12)
                }
            }
            .padding(.horizontal, 14)
        }
        .skeletonPulse()
    }
}
