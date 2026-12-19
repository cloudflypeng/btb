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
            header
            categoryRow
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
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

    // MARK: 页头

    private var header: some View {
        MobileLandingHeader(title: title, onBack: { dismiss() })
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

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(videos.prefix(visibleCount).enumerated()), id: \.element.id) { index, video in
                    if index < 3 {
                        topRow(rank: index + 1, video: video)
                    } else {
                        normalRow(video: video)
                    }
                    Bili.line(scheme)
                        .frame(height: 0.5)
                        .padding(.leading, 16)
                }

                if visibleCount < videos.count {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            visibleCount = min(videos.count, visibleCount + batchSize)
                        }
                    } label: {
                        Text(LandingCopy.rankingMoreTitle)
                            .biliFont(.caption)
                            .foregroundStyle(Bili.ink3(scheme))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LandingCopy.rankingMoreTitle)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            startLoad()
        }
    }

    // MARK: 行样式

    /// 前三名：徽章 + 160×90 封面。
    private func topRow(rank: Int, video: VideoItem) -> some View {
        MobileVideoLink(video: video) {
            HStack(alignment: .center, spacing: 8) {
                rankBadge(rank)
                MobileCoverImage(url: video.coverURL)
                    .frame(width: 160, height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(video.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Bili.ink(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Text(video.ownerName)
                            .lineLimit(1)
                        Text(video.viewText)
                    }
                    .biliFont(.meta, numeric: true)
                    .foregroundStyle(Bili.ink3(scheme))
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
    }

    /// 4 名以后：104×59 封面 + 标题 + 「UP 名 · 播放量」。
    private func normalRow(video: VideoItem) -> some View {
        MobileVideoLink(video: video) {
            HStack(alignment: .top, spacing: 10) {
                MobileCoverImage(url: video.coverURL)
                    .frame(width: 104, height: 59)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text(video.title)
                        .biliFont(.gridTitle)
                        .foregroundStyle(Bili.ink(scheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(video.ownerName) · \(video.viewText)")
                        .biliFont(.meta, numeric: true)
                        .foregroundStyle(Bili.ink3(scheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
    }

    private func rankBadge(_ rank: Int) -> some View {
        Text("\(rank)")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(
                rank == 1 ? Bili.pink : (rank == 2 ? Color(hex: 0xFF7F24) : Color(hex: 0x3EA6FF)),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
    }

    private var skeleton: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 20, height: 20)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 160, height: 90)
                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBar(height: 16)
                            SkeletonBar(width: 90, height: 12)
                        }
                    }
                }
                ForEach(0..<5, id: \.self) { _ in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 104, height: 59)
                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBar(height: 14)
                            SkeletonBar(width: 120, height: 12)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .scrollIndicators(.hidden)
        .skeletonPulse()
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
