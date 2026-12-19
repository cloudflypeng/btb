import SwiftUI

/// 首页（规格 §3）：顶栏（头像 34 + 搜索圆条）→ 分类条「推荐 / 热门」→ 滚动内容
/// （通栏大卡 1 个 → 双列网格；热门为列表流）。
struct MobileHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(MobileRouter.self) private var router

    @State private var showSearch = false
    /// 等待状态机：0–400ms 不显示 → 400ms–超时 骨架 → >超时 切失败态（设计规格 §2）。
    @State private var wait = MobileWaitMachine()
    @State private var scrollToTopToken = 0

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]
    /// 首页分类条只有「推荐 / 热门」；排行榜与分区在「发现」里（§5）。
    private let tabs: [HomeTab] = [.recommend, .hot]

    private var currentTab: HomeTab {
        model.homeTab == .hot ? .hot : .recommend
    }

    private var firstLoad: Bool {
        model.isLoading && model.videos.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            tabStrip
            feed
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showSearch) {
            MobileSearchView()
        }
        .mobileWait(
            pending: firstLoad,
            failed: model.errorMessage != nil,
            machine: wait
        )
        .mobileOfflineBanner()
    }

    // MARK: 顶栏（§3，高 46）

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

            BiliSearchPill(text: "搜索视频、番剧或up主") {
                showSearch = true
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .frame(height: 46)
    }

    @ViewBuilder
    private var avatar: some View {
        if let url = model.activeAccount?.avatarURL {
            BtbAvatar(url: url, size: 34)
        } else {
            Circle()
                .fill(Bili.canvasAlt(scheme))
                .frame(width: 34, height: 34)
                .overlay {
                    Image(systemName: "person")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Bili.ink3(scheme))
                }
        }
    }

    // MARK: 分类条（§3，高 40；选中 pink + 20×3 下划线距底 4）

    private var tabStrip: some View {
        HStack(spacing: 36) {
            ForEach(tabs) { tab in
                let selected = currentTab == tab
                Button {
                    select(tab)
                } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Text(tab.title)
                            .biliFont(.tab(selected))
                            .foregroundStyle(selected ? Bili.pink : Bili.ink2(scheme))
                        Spacer().frame(height: 4)
                        Capsule()
                            .fill(Bili.pink)
                            .frame(width: 20, height: 3)
                            .opacity(selected ? 1 : 0)
                        Spacer().frame(height: 4)
                    }
                    .frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 40)
    }

    private func select(_ tab: HomeTab) {
        if model.homeTab == tab {
            scrollToTopToken += 1
        } else {
            Task { await model.selectHomeTab(tab) }
        }
    }

    // MARK: 滚动内容

    private var feed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    Color.clear
                        .frame(height: 0)
                        .id("home.top")
                    content
                }
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await model.refreshHome()
            }
            .tint(Bili.pink)
            .id(model.homeTab)
            .onChange(of: scrollToTopToken) { _, _ in
                proxy.scrollTo("home.top", anchor: .top)
            }
            .onChange(of: router.retapToken) { _, _ in
                proxy.scrollTo("home.top", anchor: .top)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if currentTab == .hot {
            hotContent
        } else {
            recommendContent
        }
    }

    /// 推荐流（设计规格 §3）：骨架 / 失败态 / 空态 / 内容都走同一套等待状态机。
    @ViewBuilder
    private var recommendContent: some View {
        switch wait.phase {
        case .failed:
            if model.videos.isEmpty {
                MobileFailureState { retryHome() }
                    .padding(.top, 120)
            } else {
                // 已经有旧数据：失败提示只是一条轻提示，不清空列表。
                VStack(spacing: 0) {
                    MobileFailureBanner { retryHome() }
                    recommendFeed
                }
            }
        case .skeleton:
            BiliHomeSkeleton()
                .transition(.opacity)
        case .waiting:
            Color.clear.frame(height: 480)
        case .idle:
            if model.videos.isEmpty {
                emptyState
            } else {
                recommendFeed
            }
        }
    }

    /// 「重试」：立刻回到骨架态；按钮本身禁用 1s 防连点。
    private func retryHome() {
        wait.retry()
        Task { await model.loadHome() }
    }

    // MARK: 热门 tab（批次四 §2）

    /// 热门榜：骨架 10 条 / 空态 / 错误态 / 榜单列表。
    @ViewBuilder
    private var hotContent: some View {
        switch wait.phase {
        case .failed:
            if model.videos.isEmpty {
                MobileFailureState { retryHome() }
                    .padding(.top, 120)
            } else {
                VStack(spacing: 0) {
                    MobileFailureBanner { retryHome() }
                    hotList
                }
            }
        case .skeleton:
            MobileHotTabSkeleton()
                .transition(.opacity)
        case .waiting:
            Color.clear.frame(height: 480)
        case .idle:
            if model.videos.isEmpty {
                MobileHotTabStateView(
                    icon: "flame",
                    iconSize: 32,
                    title: MobileHotTabCopy.emptyTitle,
                    actionTitle: MobileHotTabCopy.emptyAction
                ) {
                    retryHome()
                }
            } else {
                hotList
            }
        }
    }

    private var recommendFeed: some View {
        let videos = model.videos
        return VStack(spacing: 0) {
            if let hero = videos.first {
                BiliHeroCard(video: hero)
            }

            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(Array(videos.dropFirst())) { video in
                    BiliGridCard(video: video)
                        .prefetchCovers(videos, after: video, lookahead: 4)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 12)

            InfiniteScrollFooter(
                isLoading: model.isLoading || model.homePager.isLoadingMore,
                hasMore: model.homePager.hasMore,
                failed: model.homePager.failed
            ) {
                Task { await model.loadHomeMore() }
            }
        }
    }

    /// 榜单式列表：前三名带序号徽章（粉/橙/蓝），四名以后普通行。
    private var hotList: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.videos.enumerated()), id: \.element.id) { index, video in
                Group {
                    if index < 3 {
                        MobileHotTabRow.top(rank: index + 1, video: video)
                    } else {
                        MobileHotTabRow.normal(video: video)
                    }
                }
                .prefetchCovers(model.videos, after: video, lookahead: 4)

                Bili.line(scheme)
                    .frame(height: 0.5)
                    .padding(.leading, 16)
            }

            InfiniteScrollFooter(
                isLoading: model.isLoading || model.homePager.isLoadingMore,
                hasMore: model.homePager.hasMore,
                failed: model.homePager.failed
            ) {
                Task { await model.loadHomeMore() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            BiliTvFace()
                .frame(width: 48, height: 48)
                .foregroundStyle(Bili.ink3(scheme))
            Text("还没有推荐内容")
                .biliFont(.body)
                .foregroundStyle(Bili.ink2(scheme))
            Button {
                Task { await model.loadHome() }
            } label: {
                Text("刷新")
                    .biliFont(.pill)
                    .foregroundStyle(Bili.ink(scheme))
                    .padding(.horizontal, 16)
                    .frame(height: 32)
                    .overlay {
                        Capsule().strokeBorder(Bili.fieldBorder(scheme), lineWidth: 1)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 160)
    }

    // MARK: 供 Dynamic / 其他页复用的旧卡片
}

/// 搜索圆条（§3 / §5）：高 34、圆角 17、白底 + 1pt fieldBorder，放大镜 16 + 占位 14 ink3。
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
