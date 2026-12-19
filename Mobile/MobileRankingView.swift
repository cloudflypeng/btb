import SwiftUI

/// 排行榜页（批次三规格 §2）：页头 + 顶部分类行（综合热门 / 每周必看 / 入站必刷）
/// + 前三名徽章大图行 + 4 名以后普通行 + 底部「全部上榜视频」就地追加。
struct MobileRankingView: View {
    /// 分区榜：传入分区时按分区 rid 取榜；nil 为综合热门。
    var partition: LandingPartition? = nil

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var selection: RankingCategory = .hot
    @State private var videos: [VideoItem] = []
    @State private var visibleCount = 13
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showMore = false
    /// 等待状态机：0–400ms 不显示 → 400ms–超时 骨架 → 超时 切失败态（设计规格 §2）。
    @State private var wait = MobileWaitMachine()
    /// 自己发起的加载：换请求时作废上一次（取消任务 + 序号丢弃过期结果）。
    @State private var loadTask: Task<Void, Never>?
    @State private var loadID = UUID()

    enum RankingCategory: Hashable {
        case hot
        case weekly
        case inflow
    }

    private var title: String {
        partition?.name ?? "排行榜"
    }

    private let batchSize = 10

    var body: some View {
        VStack(spacing: 0) {
            categoryRow
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Apple.bg(scheme).ignoresSafeArea())
        // 原生导航栏 + 系统大标题模式（34 Bold，滚动收成 inline），不自绘标题与返回按钮。
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
        .hidesMobileTabBar()
        .task(id: partition?.rid ?? 0) {
            startLoad()
        }
        .onDisappear {
            loadTask?.cancel()
        }
        .mobileWait(pending: isLoading && videos.isEmpty, failed: errorMessage != nil, machine: wait)
        .mobileOfflineBanner()
        .navigationDestination(isPresented: $showMore) {
            MobileWeeklyView()
        }
    }

    // MARK: 顶部分类行（左对齐）

    private var categoryRow: some View {
        MobileLandingCategoryRow(
            items: [
                (value: RankingCategory.hot, title: "综合热门"),
                (value: RankingCategory.weekly, title: "每周必看"),
                (value: RankingCategory.inflow, title: "入站必刷"),
            ],
            selection: $selection
        ) { value in
            switch value {
            case .hot:
                selection = .hot
            case .weekly:
                // 「每周必看」直接打开每周必看页。
                showMore = true
            case .inflow:
                selection = .inflow
            }
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        if LandingDebug.forceError {
            MobileLandingErrorView {
                retry()
            }
        } else if LandingDebug.forceEmpty {
            MobileLandingStateView(
                icon: "chart.bar.xaxis",
                title: LandingCopy.rankingEmptyTitle,
                subtitle: LandingCopy.rankingEmptyAction
            )
        } else if selection == .inflow {
            MobileLandingStateView(
                icon: "chart.bar.xaxis",
                title: LandingCopy.rankingEmptyTitle,
                subtitle: LandingCopy.rankingEmptyAction
            )
            .padding(.top, 40)
        } else {
            switch wait.phase {
            case .failed:
                if videos.isEmpty {
                    // 失败态下仍可下拉重试。
                    ScrollView {
                        MobileFailureState { retry() }
                            .padding(.top, 120)
                    }
                    .scrollIndicators(.hidden)
                    .refreshable { startLoad() }
                } else {
                    // 已经有旧数据：失败只是一条轻提示，不清空列表。
                    VStack(spacing: 0) {
                        MobileFailureBanner { retry() }
                        list
                    }
                }
            case .skeleton:
                skeleton
            case .waiting:
                Color.clear.frame(height: 40)
            case .idle:
                if videos.isEmpty {
                    MobileLandingStateView(
                        icon: "chart.bar.xaxis",
                        title: LandingCopy.rankingEmptyTitle,
                        subtitle: LandingCopy.rankingEmptyAction
                    )
                } else {
                    list
                }
            }
        }
    }

    /// 单列纵向大卡（批 B §2.2）：封面 353×16:9、左上序号徽章、右下时长角标，
    /// 标题 `cardTitle` 17/22 两行、副行 `caption` 13/18；卡间距 12。
    private var list: some View {
        ScrollView {
            LazyVStack(spacing: Apple.Metric.cardSpacing) {
                ForEach(Array(videos.prefix(visibleCount).enumerated()), id: \.element.id) { index, video in
                    AppleLargeVideoCard(
                        video: video,
                        subtitle: subtitle(for: video),
                        rank: index + 1
                    )
                }

                if visibleCount < videos.count {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            visibleCount = min(videos.count, visibleCount + batchSize)
                        }
                    } label: {
                        Text(LandingCopy.rankingMoreTitle)
                            .appleFont(Apple.Typeface.caption)
                            .foregroundStyle(Apple.label3(scheme))
                            .frame(maxWidth: .infinity)
                            .frame(height: Apple.Metric.hitArea)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MobilePressStyle(scale: nil))
                    .accessibilityLabel(LandingCopy.rankingMoreTitle)
                }
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            .padding(.top, Apple.Metric.Grid.md)
            .padding(.bottom, Apple.Metric.Grid.xl)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            startLoad()
            // 刷新完成：一次 success 触感（不叠加）。
            MobileHaptics.refreshComplete()
        }
    }

    /// 副行「UP 名 · 播放量」。
    private func subtitle(for video: VideoItem) -> String {
        let owner = video.ownerName.isEmpty ? "未知 UP 主" : video.ownerName
        let views = MobileFormat.count(video.viewCount)
        return views.isEmpty ? owner : "\(owner) · \(views)"
    }

    private var skeleton: some View {
        ScrollView {
            VStack(spacing: Apple.Metric.cardSpacing) {
                ForEach(0..<3, id: \.self) { _ in
                    AppleLargeCardSkeleton()
                }
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            .padding(.top, Apple.Metric.Grid.md)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: 加载

    /// 发起一次加载：作废上一次请求（取消任务），再用新的序号发一次。
    private func startLoad() {
        loadTask?.cancel()
        let id = UUID()
        loadID = id
        loadTask = Task { await load(id: id) }
    }

    /// 「重试」：立刻回到骨架态，并取消还挂着的上一次请求。
    private func retry() {
        wait.retry()
        startLoad()
    }

    private func load(id: UUID) async {
        isLoading = true
        errorMessage = nil
        defer { if loadID == id { isLoading = false } }
        do {
            let items = try await LandingAPI.rankingVideos(
                core: model.core,
                rid: partition?.rid ?? 0
            )
            // 过期结果直接丢掉（新的请求说了算）。
            guard loadID == id else { return }
            videos = items
            visibleCount = 13
        } catch {
            guard loadID == id else { return }
            videos = []
            errorMessage = LandingCopy.errorTitle
        }
    }
}
