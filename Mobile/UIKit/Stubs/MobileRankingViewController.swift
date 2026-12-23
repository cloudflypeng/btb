import UIKit

/// 排行榜页（批次三规格 §2，UIKit 版）：系统大标题导航栏 + 左对齐分类行
/// （综合热门 / 每周必看 / 入站必刷）+ 大卡列表（带序号徽章）+ 底部「全部上榜视频」就地追加。
/// 传入分区时按分区 rid 取榜；nil 为综合热门。
final class MobileRankingViewController: UIViewController {

    private enum RankingCategory: String {
        case hot
        case weekly
        case inflow
    }

    private let partition: LandingPartition?
    private var model: AppModel { MobileUIShell.shared.model }

    private let offlineBanner = OfflineBannerView()
    private var categoryRow: LandingCategoryRow!
    private let contentHost = UIView()

    private var selection: RankingCategory = .hot
    private var videos: [VideoItem] = []
    private var visibleCount = 13
    private var isLoading = false
    private var errorMessage: String?

    private let wait = MobileWaitMachine()
    private var waitKey: MobileWaitKey?
    private var lastPhase: MobileWaitPhase = .idle

    private var loadTask: Task<Void, Never>?
    private var loadID = UUID()
    private var contentSignature = "\u{0}"

    private let batchSize = 10

    init(partition: LandingPartition? = nil) {
        self.partition = partition
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.bg
        navigationItem.title = partition?.name ?? "排行榜"
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.backButtonDisplayMode = .minimal

        categoryRow = LandingCategoryRow(
            items: [
                .init(id: RankingCategory.hot.rawValue, title: "综合热门"),
                .init(id: RankingCategory.weekly.rawValue, title: "每周必看"),
                .init(id: RankingCategory.inflow.rawValue, title: "入站必刷"),
            ],
            selectedID: RankingCategory.hot.rawValue
        ) { [weak self] id in
            self?.handleCategory(id)
        }

        contentHost.translatesAutoresizingMaskIntoConstraints = false

        let column = UIStackView(arrangedSubviews: [offlineBanner, categoryRow, contentHost])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = 0
        column.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            column.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            column.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        armWaitObservation()
        applyState()
        startLoad()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if navigationController?.navigationBar.prefersLargeTitles == false {
            navigationController?.navigationBar.prefersLargeTitles = true
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        loadTask?.cancel()
    }

    // MARK: 分类行

    private func handleCategory(_ id: String) {
        guard let category = RankingCategory(rawValue: id) else { return }
        if category == .weekly {
            // 「每周必看」直接打开每周必看页。
            navigationController?.pushViewController(MobileWeeklyViewController(), animated: true)
            return
        }
        if selection != category {
            selection = category
            applyState()
        }
        categoryRow.setSelected(id)
    }

    // MARK: 状态 → 内容

    private func armWaitObservation() {
        observeModel({ [weak self] in
            _ = self?.wait.phase
        }, onChange: { [weak self] in
            self?.armWaitObservation()
            self?.applyState()
        })
    }

    private func applyState() {
        let pending = isLoading && videos.isEmpty
        let failed = errorMessage != nil
        let key = MobileWaitKey(pending: pending, failed: failed)
        if key != waitKey {
            waitKey = key
            wait.update(pending: pending, failed: failed)
        }
        let phase = wait.phase
        if phase != lastPhase {
            if phase == .failed {
                MobileHaptics.error()
            }
            lastPhase = phase
        }

        let ids = videos.prefix(visibleCount).map(\.bvid).joined(separator: ",")
        let signature = [
            LandingDebug.state ?? "",
            selection.rawValue,
            "\(phase)",
            "\(videos.count)",
            "\(visibleCount)",
            ids,
            errorMessage == nil ? "ok" : "err",
        ].joined(separator: "|")
        guard signature != contentSignature else { return }
        contentSignature = signature
        rebuildContent(phase: phase)
    }

    private func rebuildContent(phase: MobileWaitPhase) {
        contentHost.subviews.forEach { $0.removeFromSuperview() }

        if LandingDebug.forceError {
            pinState(LandingErrorView { [weak self] in self?.retry() })
            return
        }
        if LandingDebug.forceEmpty {
            pinState(LandingStateView(
                icon: "chart.bar.xaxis",
                title: LandingCopy.rankingEmptyTitle,
                subtitle: LandingCopy.rankingEmptyAction
            ))
            return
        }
        if selection == .inflow {
            pinState(LandingStateView(
                icon: "chart.bar.xaxis",
                title: LandingCopy.rankingEmptyTitle,
                subtitle: LandingCopy.rankingEmptyAction
            ), topInset: 40)
            return
        }

        switch phase {
        case .failed:
            if videos.isEmpty {
                let scroll = makeFailureScroll()
                pinFilling(scroll)
            } else {
                let stack = UIStackView(arrangedSubviews: [
                    FailureBannerView(onRetry: { [weak self] in self?.retry() }),
                    makeList(),
                ])
                stack.axis = .vertical
                stack.alignment = .fill
                stack.spacing = 0
                pinFilling(stack)
            }
        case .skeleton:
            let scroll = discoverScrollView()
            let skeleton = HomeLargeCardSkeletonView()
            discoverPinScrollContent(
                skeleton,
                in: scroll,
                horizontalInset: AppleUI.Metric.pageMargin,
                topInset: AppleUI.Metric.Grid.md,
                bottomInset: AppleUI.Metric.Grid.xl
            )
            pinFilling(scroll)
        case .waiting:
            let spacer = UIView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 40).isActive = true
            contentHost.addSubview(spacer)
            NSLayoutConstraint.activate([
                spacer.topAnchor.constraint(equalTo: contentHost.topAnchor),
                spacer.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
                spacer.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            ])
        case .idle:
            if videos.isEmpty {
                pinState(LandingStateView(
                    icon: "chart.bar.xaxis",
                    title: LandingCopy.rankingEmptyTitle,
                    subtitle: LandingCopy.rankingEmptyAction
                ))
            } else {
                pinFilling(makeList())
            }
        }
    }

    private func makeFailureScroll() -> UIScrollView {
        let scroll = discoverScrollView()
        let refresh = UIRefreshControl()
        refresh.tintColor = AppleUI.accent
        refresh.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scroll.refreshControl = refresh

        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        host.heightAnchor.constraint(equalToConstant: 96 + 120).isActive = true
        let failure = FailureStateView(onRetry: { [weak self] in self?.retry() })
        host.addFilling(failure, insets: UIEdgeInsets(top: 120, left: 0, bottom: 0, right: 0))
        discoverPinScrollContent(host, in: scroll)
        return scroll
    }

    /// 单列纵向大卡列表 + 底部「全部上榜视频」。
    private func makeList() -> UIView {
        let scroll = discoverScrollView()
        let refresh = UIRefreshControl()
        refresh.tintColor = AppleUI.accent
        refresh.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scroll.refreshControl = refresh

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = AppleUI.Metric.cardSpacing

        let shown = Array(videos.prefix(visibleCount))
        for (index, video) in shown.enumerated() {
            let entry = MobileHomeEntry(video: video, rank: index + 1)
            let card = HomeLargeVideoCardView(entry: entry) { [weak self] in
                self?.openVideo(video)
            }
            stack.addArrangedSubview(card)
        }

        if visibleCount < videos.count {
            let more = ActionControl(pressScale: nil) { [weak self] in
                guard let self else { return }
                self.visibleCount = min(self.videos.count, self.visibleCount + self.batchSize)
                self.applyState()
            }
            let label = UILabel.bili(
                LandingCopy.rankingMoreTitle,
                .caption,
                color: AppleUI.label3,
                alignment: .center
            )
            label.isUserInteractionEnabled = false
            more.addFilling(label)
            more.heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea).isActive = true
            more.isAccessibilityElement = true
            more.accessibilityLabel = LandingCopy.rankingMoreTitle
            more.accessibilityTraits = .button
            stack.addArrangedSubview(more)
        }

        discoverPinScrollContent(
            stack,
            in: scroll,
            horizontalInset: AppleUI.Metric.pageMargin,
            topInset: AppleUI.Metric.Grid.md,
            bottomInset: AppleUI.Metric.Grid.xl
        )
        return scroll
    }

    private func pinState(_ state: UIView, topInset: CGFloat = 0) {
        state.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: contentHost.topAnchor, constant: topInset),
            state.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
        ])
    }

    private func pinFilling(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: contentHost.topAnchor),
            child.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            child.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
        ])
    }

    // MARK: 交互

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        MobileUIShell.shared.presentPlayer(video)
    }

    @objc private func handleRefresh() {
        startLoad()
        // 刷新完成：一次 success 触感（不叠加）。
        MobileHaptics.refreshComplete()
        // SwiftUI 的 refreshable 在 startLoad() 返回后立即收起；UIKit 手动收起。
        for case let scroll as UIScrollView in contentHost.subviews {
            scroll.refreshControl?.endRefreshing()
        }
        if let stack = contentHost.subviews.first(where: { $0 is UIStackView }) as? UIStackView {
            for case let scroll as UIScrollView in stack.arrangedSubviews {
                scroll.refreshControl?.endRefreshing()
            }
        }
    }

    // MARK: 加载

    /// 发起一次加载：作废上一次请求（取消任务），再用新的序号发一次。
    private func startLoad() {
        loadTask?.cancel()
        let id = UUID()
        loadID = id
        loadTask = Task { [weak self] in await self?.load(id: id) }
    }

    /// 「重试」：立刻回到骨架态，并取消还挂着的上一次请求。
    private func retry() {
        wait.retry()
        startLoad()
    }

    private func load(id: UUID) async {
        isLoading = true
        errorMessage = nil
        applyState()
        defer {
            if loadID == id {
                isLoading = false
                applyState()
            }
        }
        do {
            let items = try await LandingAPI.rankingVideos(
                core: model.core,
                rid: partition?.rid ?? 0
            )
            guard loadID == id else { return }
            videos = items
            visibleCount = 13
            applyState()
        } catch {
            guard loadID == id else { return }
            videos = []
            errorMessage = LandingCopy.errorTitle
            applyState()
        }
    }
}
