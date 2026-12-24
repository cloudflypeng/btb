import UIKit

/// 直播列表页（`MobileLiveListView` 的 UIKit 版）：
/// 自带头部（标题 + 关注开播数 + 刷新）→ 筛选胶囊（直播中 / 全部关注）→ 2 列直播间卡片；
/// 支持下拉刷新与无限翻页，未登录 / 加载骨架 / 空态 / 错误态统一走 UIKit 组件。
final class MobileLiveListViewController: UIViewController, UIScrollViewDelegate {
    private var model: AppModel { MobileUIShell.shared.model }

    // 头部
    private let titleLabel = UILabel(text: "直播", font: .systemFont(ofSize: 20, weight: .bold), color: AppThemeUI.text)
    private let followStrip = UIStackView()
    private let followLabel = UILabel(
        text: nil,
        font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        color: AppThemeUI.secondary
    )
    private lazy var refreshButton = RefreshCircleButton { [weak self] in
        self?.refreshTapped()
    }

    // 筛选
    private let filterRow = UIStackView()
    private var pills: [LiveFeedFilter: BiliPillControl] = [:]

    // 列表
    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private let bodyHost = UIView()
    private let footer = InfiniteFooterView()

    private var renderedSignature = "\u{0}"
    private var didRequestInitialLoad = false
    private var isManualRefreshing = false

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never

        buildHeader()
        buildFilters()
        buildScroll()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: 构建

    private func buildHeader() {
        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)

        let dot = UIView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.backgroundColor = UIColor(hex: 0xFF3B5C)
        dot.layer.cornerRadius = 3
        followStrip.axis = .horizontal
        followStrip.alignment = .center
        followStrip.spacing = 4
        followStrip.translatesAutoresizingMaskIntoConstraints = false
        followStrip.addArrangedSubview(dot)
        followStrip.addArrangedSubview(followLabel)
        followStrip.isHidden = true
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 6),
            dot.heightAnchor.constraint(equalToConstant: 6),
        ])

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        refreshButton.translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView(arrangedSubviews: [titleLabel, followStrip, UIView(), refreshButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(row)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            row.topAnchor.constraint(equalTo: header.topAnchor, constant: 2),
            row.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -8),
            row.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10),
            refreshButton.widthAnchor.constraint(equalToConstant: 44),
            refreshButton.heightAnchor.constraint(equalToConstant: 44),
        ])
        nextAnchorAfterHeader = header.bottomAnchor
    }

    private var nextAnchorAfterHeader: NSLayoutYAxisAnchor?

    private func buildFilters() {
        filterRow.axis = .horizontal
        filterRow.alignment = .center
        filterRow.spacing = 8
        filterRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filterRow)

        for filter in LiveFeedFilter.allCases {
            let pill = BiliPillControl(title: filter.title, isSelected: model.liveFeedFilter == filter) { [weak self] in
                self?.model.setLiveFeedFilter(filter)
            }
            pills[filter] = pill
            filterRow.addArrangedSubview(pill)
        }
        filterRow.addArrangedSubview(UIView())

        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = AppThemeUI.divider
        view.addSubview(divider)

        NSLayoutConstraint.activate([
            filterRow.topAnchor.constraint(equalTo: nextAnchorAfterHeader ?? view.safeAreaLayoutGuide.topAnchor),
            filterRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            filterRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            filterRow.bottomAnchor.constraint(equalTo: divider.topAnchor, constant: -8),

            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 0.5),
        ])
        nextAnchorAfterFilters = divider.bottomAnchor
    }

    private var nextAnchorAfterFilters: NSLayoutYAxisAnchor?

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.delegate = self
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        refreshControl.tintColor = AppThemeUI.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        footer.onLoadMore = { [weak self] in
            guard let self else { return }
            Task { await self.model.loadMoreLive() }
        }

        contentStack.addArrangedSubview(bodyHost)
        contentStack.addArrangedSubview(footer)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: nextAnchorAfterFilters ?? view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    // MARK: 交互

    private func reload() {
        Task { await model.loadLiveFeed(reset: true) }
    }

    private func refreshTapped() {
        isManualRefreshing = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadLiveFeed(reset: true)
            self.isManualRefreshing = false
            self.refreshButton.unlock()
            self.applyModel()
        }
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadLiveFeed(reset: true)
            self.refreshControl.endRefreshing()
        }
    }

    private func openRoom(_ room: LiveRoom) {
        navigationController?.pushViewController(MobileLiveRoomViewController(room: room), animated: true)
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.hasAccount
            _ = self.model.isLoadingLive
            _ = self.model.liveRooms
            _ = self.model.filteredLiveRooms
            _ = self.model.liveFeedFilter
            _ = self.model.liveError
            _ = self.model.liveHasMore
            _ = self.model.liveFollowedLiveCount
            _ = self.model.liveLoaded
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        // 首次加载：与源 `.task` 一致（核心就绪 + 已登录 + 还没拉过/列表为空）。
        if !didRequestInitialLoad,
           model.coreState == .ready,
           model.hasAccount,
           !model.liveLoaded || model.liveRooms.isEmpty {
            didRequestInitialLoad = true
            Task { await model.loadLiveFeed(reset: true) }
        }

        // 头部关注开播数
        let followed = model.liveFollowedLiveCount
        followStrip.isHidden = followed <= 0
        followLabel.text = "\(followed) 个关注正在直播"

        // 筛选胶囊
        for filter in LiveFeedFilter.allCases {
            pills[filter]?.setPillSelected(model.liveFeedFilter == filter)
        }

        // 刷新按钮可用态
        refreshButton.isEnabled = !isManualRefreshing && !model.isLoadingLive && model.hasAccount

        // 内容
        let signature = bodySignature()
        if signature != renderedSignature {
            renderedSignature = signature
            renderBody(signature)
        }

        // 页脚
        footer.update(
            isLoading: model.isLoadingLive,
            hasMore: model.liveHasMore,
            failed: model.liveError != nil,
            endText: "没有更多直播间了"
        )
    }

    private func bodySignature() -> String {
        if !model.hasAccount { return "login" }
        if model.isLoadingLive && model.liveRooms.isEmpty { return "loading" }
        if let error = model.liveError, model.liveRooms.isEmpty { return "error|\(error)" }
        let rooms = model.filteredLiveRooms
        if rooms.isEmpty {
            return "empty|\(model.liveFeedFilter.rawValue)|\(model.liveRooms.isEmpty ? 0 : 1)"
        }
        let items = rooms.map { room in
            "\(room.roomID)|\(room.title)|\(room.anchorName)|\(room.areaName)|\(room.popularText)|\(room.liveStatus)|\(room.coverURL?.absoluteString ?? "")|\(room.avatarURL?.absoluteString ?? "")"
        }.joined(separator: ";")
        return "grid|\(model.liveFeedFilter.rawValue)|\(items)"
    }

    private func renderBody(_ signature: String) {
        bodyHost.subviews.forEach { $0.removeFromSuperview() }

        if signature == "login" {
            let gate = LoginGateView(
                icon: "dot.radiowaves.left.and.right",
                title: "登录后查看关注的直播",
                message: "关注的主播开播后会出现在这里"
            ) { [weak self] in
                self?.model.presentLogin()
            }
            bodyHost.addSubview(gate)
            NSLayoutConstraint.activate([
                gate.topAnchor.constraint(equalTo: bodyHost.topAnchor, constant: 90),
                gate.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
                gate.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor),
                gate.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
            ])
            return
        }

        if signature == "loading" {
            let grid = makeSkeletonGrid()
            bodyHost.addSubview(grid)
            NSLayoutConstraint.activate([
                grid.topAnchor.constraint(equalTo: bodyHost.topAnchor),
                grid.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
                grid.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor),
                grid.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
            ])
            return
        }

        if signature.hasPrefix("error|") {
            let banner = ErrorBannerView(text: model.liveError ?? LandingCopy.errorTitle) { [weak self] in
                self?.reload()
            }
            bodyHost.addSubview(banner)
            NSLayoutConstraint.activate([
                banner.topAnchor.constraint(equalTo: bodyHost.topAnchor, constant: 14),
                banner.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor, constant: 14),
                banner.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor, constant: -14),
                banner.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor, constant: -14),
            ])
            return
        }

        if signature.hasPrefix("empty|") {
            let isLiveFilter = model.liveFeedFilter == .live
            let showAction = isLiveFilter && !model.liveRooms.isEmpty
            let state = LandingStateView(
                icon: isLiveFilter ? "moon.zzz" : "dot.radiowaves.left.and.right",
                title: isLiveFilter ? "关注的主播都还没开播" : "还没有关注的直播间",
                subtitle: nil,
                actionTitle: showAction ? "查看全部关注" : nil
            ) { [weak self] in
                self?.model.setLiveFeedFilter(.all)
            }
            let host = UIView()
            host.translatesAutoresizingMaskIntoConstraints = false
            host.addFilling(state)
            bodyHost.addSubview(host)
            NSLayoutConstraint.activate([
                host.topAnchor.constraint(equalTo: bodyHost.topAnchor, constant: 60),
                host.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
                host.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor),
                host.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
            ])
            return
        }

        let grid = makeGrid(model.filteredLiveRooms)
        bodyHost.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: bodyHost.topAnchor),
            grid.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
        ])
    }

    private func makeGrid(_ rooms: [LiveRoom]) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        var index = 0
        while index < rooms.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .top
            row.distribution = .fillEqually
            row.spacing = 12

            let left = rooms[index]
            row.addArrangedSubview(LiveRoomCardView(room: left) { [weak self] in
                self?.openRoom(left)
            })
            if index + 1 < rooms.count {
                let right = rooms[index + 1]
                row.addArrangedSubview(LiveRoomCardView(room: right) { [weak self] in
                    self?.openRoom(right)
                })
            } else {
                let spacer = UIView()
                spacer.translatesAutoresizingMaskIntoConstraints = false
                row.addArrangedSubview(spacer)
            }
            stack.addArrangedSubview(row)
            index += 2
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
        ])
        return container
    }

    private func makeSkeletonGrid() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        for _ in 0..<3 {
            let row = UIStackView(arrangedSubviews: [LiveSkeletonCardView(), LiveSkeletonCardView()])
            row.axis = .horizontal
            row.alignment = .top
            row.distribution = .fillEqually
            row.spacing = 12
            stack.addArrangedSubview(row)
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
        ])
        return container
    }

    // MARK: 滚动

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let remaining = scrollView.contentSize.height - scrollView.contentOffset.y - scrollView.bounds.height
        if remaining < 320 {
            footer.triggerIfNeeded()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if scrollView.contentSize.height > 0, scrollView.contentSize.height <= scrollView.bounds.height + 100 {
            footer.triggerIfNeeded()
        }
    }
}
