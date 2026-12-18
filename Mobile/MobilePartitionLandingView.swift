import SwiftUI

/// 分区落地页（批次三规格 §1）：页头 + 分段（全部 / 最新 / 排行榜）+ 双列视频网格。
/// 视频卡复用首页的双列卡 `BiliGridCard`。
struct MobilePartitionLandingView: View {
    let partition: LandingPartition

    @Environment(AppModel.self) private var model
    @Environment(MobileRouter.self) private var router
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var segment: PartitionSegment = .all
    @State private var videos: [VideoItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var skeletonEligible = false
    @State private var showAbout = false
    @State private var showRanking = false

    enum PartitionSegment: Hashable {
        case all
        case latest
        case ranking
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            segmentBar
            Rectangle()
                .fill(Bili.canvasAlt(scheme))
                .frame(height: 10)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .hidesMobileTabBar()
        .task(id: segment) {
            await load()
        }
        .task {
            // 加载超过 400ms 才出骨架，避免闪烁。
            skeletonEligible = false
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.15)) { skeletonEligible = true }
        }
        .navigationDestination(isPresented: $showRanking) {
            MobileRankingView(partition: partition)
        }
        .sheet(isPresented: $showAbout) {
            aboutSheet
        }
    }

    // MARK: 页头（高 44，返回 + 居中标题 + 更多）

    private var header: some View {
        MobileLandingHeader(title: partition.name, onBack: { dismiss() }) {
            MobileLandingMoreButton { showAbout = true }
        }
    }

    // MARK: 分段（居中）

    private var segmentBar: some View {
        MobileLandingSegmented(
            items: [
                (value: PartitionSegment.all, title: "全部"),
                (value: PartitionSegment.latest, title: "最新"),
                (value: PartitionSegment.ranking, title: "排行榜"),
            ],
            selection: $segment
        ) { value in
            if value == .ranking {
                showRanking = true
            } else {
                segment = value
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            // 从排行榜页返回时，分段回到「全部」。
            if segment == .ranking { segment = .all }
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        if LandingDebug.forceError {
            MobileLandingErrorView {
                Task { await load() }
            }
        } else if LandingDebug.forceEmpty {
            MobileLandingStateView(
                icon: "rectangle.on.rectangle",
                title: LandingCopy.partitionEmptyTitle,
                subtitle: LandingCopy.partitionEmptyAction,
                actionTitle: LandingCopy.partitionEmptyAction,
                action: { dismiss() }
            )
        } else if isLoading && videos.isEmpty {
            if skeletonEligible {
                skeleton
            } else {
                Color.clear.frame(height: 200)
            }
        } else if let errorMessage, videos.isEmpty {
            MobileLandingErrorView {
                Task { await load() }
            }
        } else if videos.isEmpty {
            MobileLandingStateView(
                icon: "rectangle.on.rectangle",
                title: LandingCopy.partitionEmptyTitle,
                actionTitle: LandingCopy.partitionEmptyAction
            ) {
                router.selectedTab = .home
                dismiss()
            }
        } else {
            grid
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(videos) { video in
                    BiliGridCard(video: video)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await load()
        }
    }

    private var skeleton: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 7) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .aspectRatio(179.0 / 110.0, contentMode: .fit)
                        SkeletonBar(height: 14)
                        SkeletonBar(width: 80, height: 12)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
        }
        .scrollIndicators(.hidden)
        .skeletonPulse()
    }

    private var aboutSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(LandingCopy.aboutPartitionTitle)
                    .biliFont(.section)
                    .foregroundStyle(Bili.ink(scheme))
                Text(partition.name)
                    .biliFont(.body)
                    .foregroundStyle(Bili.ink2(scheme))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Bili.canvas(scheme))
            .navigationTitle(LandingCopy.aboutPartitionTitle)
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }

    // MARK: 加载

    private func load() async {
        guard segment != .ranking else { return }
        let order = segment == .latest ? "pubdate" : nil
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let items = try await LandingAPI.partitionVideos(
                core: model.core,
                partition: partition,
                order: order,
                page: 1
            )
            videos = items
        } catch {
            videos = []
            errorMessage = LandingCopy.errorTitle
        }
    }
}
