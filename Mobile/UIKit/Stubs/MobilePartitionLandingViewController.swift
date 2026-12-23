import UIKit

/// 分区落地页（批次三规格 §1，UIKit 版）：页头（标题 + 更多）+ 分段（全部 / 最新 / 排行榜）
/// + 10pt 灰带 + 双列视频网格。
final class MobilePartitionLandingViewController: UIViewController {

    private enum PartitionSegment: String {
        case all
        case latest
        case ranking
    }

    private let partition: LandingPartition
    private var model: AppModel { MobileUIShell.shared.model }

    private var header: LandingHeaderView!
    private var segmentControl: LandingSegmentedControl!
    private let contentHost = UIView()

    private var segment: PartitionSegment = .all
    private var videos: [VideoItem] = []
    private var isLoading = false
    private var errorMessage: String?
    private var skeletonEligible = false

    private var loadTask: Task<Void, Never>?
    private var skeletonTask: Task<Void, Never>?
    private var loadID = UUID()
    private var contentSignature = "\u{0}"
    private var didAppearOnce = false

    init(partition: LandingPartition) {
        self.partition = partition
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas

        header = LandingHeaderView(
            title: partition.name,
            onBack: { [weak self] in self?.goBack() },
            trailing: LandingMoreButton { [weak self] in
                self?.showAbout()
            }
        )

        segmentControl = LandingSegmentedControl(
            items: [
                .init(id: PartitionSegment.all.rawValue, title: "全部"),
                .init(id: PartitionSegment.latest.rawValue, title: "最新"),
                .init(id: PartitionSegment.ranking.rawValue, title: "排行榜"),
            ],
            selectedID: PartitionSegment.all.rawValue
        ) { [weak self] id in
            self?.handleSegment(id)
        }

        let segmentHost = UIView()
        segmentHost.translatesAutoresizingMaskIntoConstraints = false
        segmentHost.addSubview(segmentControl)
        NSLayoutConstraint.activate([
            segmentControl.centerXAnchor.constraint(equalTo: segmentHost.centerXAnchor),
            segmentControl.topAnchor.constraint(equalTo: segmentHost.topAnchor, constant: 4),
            segmentControl.bottomAnchor.constraint(equalTo: segmentHost.bottomAnchor, constant: -4),
            segmentControl.leadingAnchor.constraint(equalTo: segmentHost.leadingAnchor),
            segmentControl.trailingAnchor.constraint(equalTo: segmentHost.trailingAnchor),
        ])

        let band = UIView()
        band.translatesAutoresizingMaskIntoConstraints = false
        band.backgroundColor = BiliUI.canvasAlt
        band.heightAnchor.constraint(equalToConstant: 10).isActive = true

        contentHost.translatesAutoresizingMaskIntoConstraints = false

        let column = UIStackView(arrangedSubviews: [segmentHost, band, contentHost])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = 0
        column.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)
        view.addSubview(column)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            column.topAnchor.constraint(equalTo: header.bottomAnchor),
            column.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            column.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        applyState()
        startLoad()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        if didAppearOnce {
            // 从排行榜页返回时重新加载当前分段（与 `.task(id: segment)` 一致）。
            startLoad()
        }
        didAppearOnce = true
        restartSkeletonTimer()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    private func goBack() {
        if let nav = navigationController, nav.viewControllers.first !== self {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    // MARK: 分段 / 弹层

    private func handleSegment(_ id: String) {
        guard let new = PartitionSegment(rawValue: id) else { return }
        if new == .ranking {
            navigationController?.pushViewController(
                MobileRankingViewController(partition: partition),
                animated: true
            )
            return
        }
        guard new != segment else { return }
        segment = new
        segmentControl.setSelected(id)
        startLoad()
    }

    private func showAbout() {
        let about = PartitionLandingAboutViewController(partition: partition)
        let nav = UINavigationController(rootViewController: about)
        nav.modalPresentationStyle = .pageSheet
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium()]
        }
        present(nav, animated: true)
    }

    // MARK: 骨架延时（400ms 内不出骨架）

    private func restartSkeletonTimer() {
        skeletonTask?.cancel()
        skeletonEligible = false
        skeletonTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled, let self else { return }
            self.skeletonEligible = true
            self.applyState()
        }
    }

    // MARK: 状态 → 内容

    private func applyState() {
        let ids = videos.map(\.bvid).joined(separator: ",")
        let signature = [
            LandingDebug.state ?? "",
            "\(isLoading)",
            videos.isEmpty ? "empty" : "videos",
            skeletonEligible ? "skel" : "n",
            errorMessage == nil ? "ok" : "err",
            "\(videos.count)",
            ids,
        ].joined(separator: "|")
        guard signature != contentSignature else { return }
        contentSignature = signature
        rebuildContent()
    }

    private func rebuildContent() {
        contentHost.subviews.forEach { $0.removeFromSuperview() }

        if LandingDebug.forceError {
            pinState(LandingErrorView { [weak self] in self?.startLoad() })
            return
        }
        if LandingDebug.forceEmpty {
            pinState(LandingStateView(
                icon: "rectangle.on.rectangle",
                title: LandingCopy.partitionEmptyTitle,
                actionTitle: LandingCopy.partitionEmptyAction,
                action: { [weak self] in self?.goBack() }
            ))
            return
        }
        if isLoading && videos.isEmpty {
            if skeletonEligible {
                pinFilling(makeSkeleton())
            } else {
                let spacer = UIView()
                spacer.translatesAutoresizingMaskIntoConstraints = false
                spacer.heightAnchor.constraint(equalToConstant: 200).isActive = true
                contentHost.addSubview(spacer)
                NSLayoutConstraint.activate([
                    spacer.topAnchor.constraint(equalTo: contentHost.topAnchor),
                    spacer.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
                    spacer.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
                ])
            }
            return
        }
        if errorMessage != nil, videos.isEmpty {
            pinState(LandingErrorView { [weak self] in self?.startLoad() })
            return
        }
        if videos.isEmpty {
            pinState(LandingStateView(
                icon: "rectangle.on.rectangle",
                title: LandingCopy.partitionEmptyTitle,
                actionTitle: LandingCopy.partitionEmptyAction,
                action: { [weak self] in
                    self?.navigationController?.popToRootViewController(animated: false)
                    MobileUIShell.shared.root?.showTab(.home)
                }
            ))
            return
        }
        pinFilling(makeGrid())
    }

    private func pinState(_ state: UIView) {
        state.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: contentHost.topAnchor),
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

    // MARK: 双列网格

    private func makeGrid() -> UIView {
        let scroll = discoverScrollView()
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(handleRefresh(_:)), for: .valueChanged)
        scroll.refreshControl = refresh

        let grid = UIStackView()
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 10

        var index = 0
        while index < videos.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.spacing = 10
            row.distribution = .fillEqually

            let first = videos[index]
            row.addArrangedSubview(PartitionLandingGridCardView(video: first) { [weak self] in
                self?.openVideo(first)
            })
            index += 1
            if index < videos.count {
                let second = videos[index]
                row.addArrangedSubview(PartitionLandingGridCardView(video: second) { [weak self] in
                    self?.openVideo(second)
                })
                index += 1
            } else {
                let blank = UIView()
                blank.translatesAutoresizingMaskIntoConstraints = false
                row.addArrangedSubview(blank)
            }
            grid.addArrangedSubview(row)
        }

        discoverPinScrollContent(grid, in: scroll, horizontalInset: 8, topInset: 6, bottomInset: 24)
        return scroll
    }

    private func makeSkeleton() -> UIView {
        let scroll = discoverScrollView()
        let grid = UIStackView()
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 10
        for _ in 0..<2 {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.spacing = 10
            row.distribution = .fillEqually
            row.addArrangedSubview(PartitionLandingGridSkeletonView())
            row.addArrangedSubview(PartitionLandingGridSkeletonView())
            grid.addArrangedSubview(row)
        }
        discoverPinScrollContent(grid, in: scroll, horizontalInset: 8, topInset: 6)
        return scroll
    }

    // MARK: 交互

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        MobileUIShell.shared.presentPlayer(video)
    }

    @objc private func handleRefresh(_ sender: UIRefreshControl) {
        loadTask?.cancel()
        let id = UUID()
        loadID = id
        loadTask = Task { [weak self, weak sender] in
            await self?.load(id: id)
            sender?.endRefreshing()
        }
    }

    // MARK: 加载

    private func startLoad() {
        loadTask?.cancel()
        let id = UUID()
        loadID = id
        loadTask = Task { [weak self] in await self?.load(id: id) }
    }

    private func load(id: UUID) async {
        guard segment != .ranking else { return }
        let order = segment == .latest ? "pubdate" : nil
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
            let items = try await LandingAPI.partitionVideos(
                core: model.core,
                partition: partition,
                order: order,
                page: 1
            )
            guard loadID == id else { return }
            videos = items
            applyState()
        } catch {
            guard loadID == id else { return }
            videos = []
            errorMessage = LandingCopy.errorTitle
            applyState()
        }
    }
}
