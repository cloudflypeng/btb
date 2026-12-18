import SwiftUI

enum MobileDiscoverRoute: String, Identifiable, Hashable {
    case ranking
    case weekly
    case partitions
    case articles
    case topics

    var id: String { rawValue }
}

/// 发现（规格 §5）：顶栏搜索圆条 → 分类条「发现」→ 两个入口卡（排行榜 / 每周必看）
/// → 入口列表（专栏 / 话题 / 分区 / 直播 / 番剧）。
struct MobileDiscoverView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var showSearch = false
    @State private var showLive = false
    @State private var showAnime = false
    @State private var showPush = false
    @State private var route: MobileDiscoverRoute?

    private let entryColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            tabStrip
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    entryGrid
                        .padding(.top, 4)
                    entryList
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showSearch) {
            MobileSearchView()
        }
        .navigationDestination(isPresented: $showLive) {
            MobileLiveListView()
        }
        .navigationDestination(isPresented: $showAnime) {
            MobileAnimeView()
        }
        .navigationDestination(isPresented: $showPush) {
            MobilePushLandingView()
        }
        .navigationDestination(item: $route) { route in
            switch route {
            case .ranking:
                MobileRankingView()
            case .weekly:
                MobileWeeklyView()
            case .partitions:
                MobilePartitionsView()
            case .articles:
                MobileArticleRankView()
            case .topics:
                MobileTopicSquareView()
            }
        }
        .task {
            if model.hasAccount, !model.liveLoaded {
                await model.loadLiveFeed(reset: true)
            }
        }
    }

    // MARK: 顶栏（§5，高 46）

    private var topBar: some View {
        BiliSearchPill(text: "搜索视频、番剧或up主") {
            showSearch = true
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    // MARK: 分类条（§5，高 40；单 tab「发现」+ 20×3 下划线距底 4）

    private var tabStrip: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text("发现")
                .biliFont(.tab(true))
                .foregroundStyle(Bili.pink)
            Spacer().frame(height: 4)
            Capsule()
                .fill(Bili.pink)
                .frame(width: 20, height: 3)
                .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 40)
    }

    // MARK: 主入口卡（§5，2 列、间距 8、高 92、圆角 8、内距 12/14）

    private var entryGrid: some View {
        LazyVGrid(columns: entryColumns, spacing: 8) {
            entryCard(
                title: "排行榜",
                subtitle: "全站热门视频",
                icon: "chart.bar.fill",
                tint: Bili.pink,
                background: Bili.pinkSoft(scheme)
            ) {
                route = .ranking
            }
            entryCard(
                title: "每周必看",
                subtitle: "每周精选合集",
                icon: "calendar",
                tint: Bili.blue(scheme),
                background: Bili.blueSoft(scheme)
            ) {
                route = .weekly
            }
        }
    }

    private func entryCard(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        background: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(tint)
                Spacer(minLength: 4)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Bili.ink(scheme))
                Text(subtitle)
                    .biliFont(.meta)
                    .foregroundStyle(Bili.ink2(scheme))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92, alignment: .topLeading)
            .background(background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(DiscoverPressStyle(highlight: pressHighlight, cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: 入口列表（§5，canvasAlt 圆角 8 卡片，5 行 × 54，行距 0.5pt 从 48 起）

    private var entryList: some View {
        VStack(spacing: 0) {
            discoverRow(
                title: "专栏",
                subtitle: "排行榜与深度阅读",
                icon: "doc.text",
                iconColor: Bili.blue(scheme)
            ) {
                route = .articles
            }
            rowDivider
            discoverRow(
                title: "话题",
                subtitle: "热门话题与讨论",
                icon: "number",
                iconColor: Bili.pink
            ) {
                route = .topics
            }
            rowDivider
            discoverRow(
                title: "分区",
                subtitle: "按动画、游戏、知识等分区浏览",
                icon: "square.grid.2x2",
                iconColor: Bili.blue(scheme)
            ) {
                route = .partitions
            }
            rowDivider
            discoverRow(
                title: "直播",
                subtitle: liveSubtitle,
                icon: "video",
                iconColor: Bili.pink
            ) {
                showLive = true
            }
            rowDivider
            discoverRow(
                title: "番剧",
                subtitle: "新番时间表 · 排行榜 · 追番",
                icon: "play.tv",
                iconColor: Bili.blue(scheme)
            ) {
                showAnime = true
            }
            rowDivider
            discoverRow(
                title: "推送",
                subtitle: "内容更新与系统提醒",
                icon: "bell",
                iconColor: Bili.pink
            ) {
                showPush = true
            }
        }
        .background(Bili.canvasAlt(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.top, 12)
    }

    private func discoverRow(
        title: String,
        subtitle: String,
        icon: String,
        iconColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(iconColor)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .biliFont(.bodyMedium)
                        .foregroundStyle(Bili.ink(scheme))
                    Text(subtitle)
                        .biliFont(.meta)
                        .foregroundStyle(Bili.ink3(scheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Bili.ink3(scheme))
            }
            .padding(.horizontal, 12)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(DiscoverPressStyle(highlight: pressHighlight, cornerRadius: 0))
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityAddTraits(.isButton)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Bili.line(scheme))
            .frame(height: 0.5)
            .padding(.leading, 48)
    }

    private var pressHighlight: Color {
        scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)
    }

    private var liveSubtitle: String {
        if !model.hasAccount {
            return "登录后查看关注主播的直播间"
        }
        if model.liveFollowedLiveCount > 0 {
            return "\(model.liveFollowedLiveCount) 个关注正在直播"
        }
        if model.liveLoaded {
            return "关注的直播间与实时弹幕"
        }
        return "正在获取关注主播…"
    }
}

/// 发现页卡片 / 列表行按压反馈（§1.4）：全卡高亮 4% 黑（深色 6% 白）。
private struct DiscoverPressStyle: ButtonStyle {
    let highlight: Color
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlight)
                }
            }
    }
}
