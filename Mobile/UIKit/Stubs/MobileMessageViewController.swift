import UIKit

/// 消息页（规格 07 / §11，UIKit 版）：系统导航栏（大标题「消息」+ 系统返回 + 右侧「⋯」）
/// + 三格入口 + 系统通知与会话行合并流。
///
/// 2026-12-24（规格 §11.3）：消息页不再是 Tab 页，改为被 push 的普通页：
/// - 顶栏改用系统导航栏（大标题 + 系统返回），不再自绘页头；
/// - 底部不再给标签栏留位，只留安全区（消息页是唯一例外）。
///
/// 与 `Mobile/MobileMessageView.swift` 同源同行为：
/// - 页头（高 44，上距 9 / 下距 2）：居中标题（筛选时换成筛选名 + 左返回），登录后右侧竖点菜单（刷新 / 全部标为已读）；
/// - 未登录：登录门槛（`LoginGateView`）；
/// - 已登录：四段等待状态机（空白 → 骨架 → 失败态 / 内容）、三格入口（回复与@ / 收到喜欢 / 新增粉丝）、
///   系统通知首行 + 会话行（左滑删除），下拉刷新 + 底部「没有更多了」；
/// - 系统通知 / 新增粉丝页由本页推入，番剧 season 路由推入 `MobileAnimeSeasonViewController(seasonID:)`。
final class MobileMessageViewController: UIViewController {

    private enum Filter: Hashable {
        case repliesAt
        case likes

        var title: String {
            switch self {
            case .repliesAt: return "回复与@"
            case .likes: return "收到喜欢"
            }
        }
    }

    private enum CellKind {
        case entries
        case entriesPlaceholder
        case system(BiliMessageItem)
        case row(BiliMessageItem)
        case banner
        case failureEmpty
        case empty
        case waiting
        case skeletonRow
        case loginGate
    }

    // MARK: 依赖与状态

    private var model: AppModel { MobileUIShell.shared.model }
    private let wait = MobileWaitMachine()

    private var filter: Filter?
    private var readIDs = Set<String>()
    /// 左滑删除：本地隐藏（列表数据来自服务端，删除只是不再显示）。
    private var deletedIDs = Set<String>()
    private var isResolvingVideo = false

    private var waitKey: MobileWaitKey?
    private var lastPhase: MobileWaitPhase = .idle
    private var sections: [[CellKind]] = [[], []]
    private var lastRenderKey = "\u{0}"
    private var loadRequestedForMid: Int64?

    // MARK: 视图

    private let moreButton = UIButton(type: .custom)
    private let offlineBanner = OfflineBannerView()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let footer = InfiniteFooterView()
    private var footerSignature = ""

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background
        buildHeader()
        buildTable()
        armModel()
        triggerInitialLoadIfNeeded()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 消息页是被 push 的普通页：用系统导航栏（大标题 + 系统返回）。
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        triggerInitialLoadIfNeeded()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBottomInset()
        updateOfflineInset()
        if let footer = tableView.tableFooterView, footer.frame.width != tableView.bounds.width {
            footer.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 52)
            tableView.tableFooterView = footer
        }
    }

    /// 底部只留安全区：消息页不在标签栏层，不需要给标签栏留位置（规格 §11.3 / §11.6）。
    private func updateBottomInset() {
        let bottom = max(view.safeAreaInsets.bottom, AppleUI.Metric.Grid.md)
        if abs(tableView.contentInset.bottom - bottom) > 0.5 {
            tableView.contentInset.bottom = bottom
            tableView.verticalScrollIndicatorInsets.bottom = bottom
        }
    }

    /// 离线横幅浮在列表顶部：给列表补一段顶部 inset，避免第一条被横幅盖住。
    private func updateOfflineInset() {
        let top: CGFloat = offlineBanner.isHidden ? 0 : 24
        if abs(tableView.contentInset.top - top) > 0.5 {
            tableView.contentInset.top = top
            tableView.verticalScrollIndicatorInsets.top = top
        }
    }

    // MARK: 构建

    private func buildHeader() {
        moreButton.translatesAutoresizingMaskIntoConstraints = false
        moreButton.showsMenuAsPrimaryAction = true
        moreButton.accessibilityLabel = "更多操作"
        moreButton.accessibilityTraits = .button
        let dots = MessageVerticalDotsView()
        moreButton.addFilling(dots)
        NSLayoutConstraint.activate([
            moreButton.widthAnchor.constraint(equalToConstant: 44),
            moreButton.heightAnchor.constraint(equalToConstant: 44),
        ])

        // 系统导航栏：大标题「消息」+ 右侧「⋯」（未登录时隐藏，见 updateMenu）。
        navigationItem.title = "消息"
        navigationItem.largeTitleDisplayMode = .always
    }

    /// 筛选态：标题换成筛选名（左侧始终是系统返回，回「我的」）。
    /// 清除筛选放在右侧「⋯」菜单里（不用自绘左侧按钮，免得把系统返回键顶掉）。
    private func updateNavigationItems() {
        navigationItem.title = filter?.title ?? "消息"
    }

    @objc private func clearFilter() {
        setFilter(nil)
    }

    private func buildTable() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = AppleUI.Role.background
        tableView.separatorStyle = .none
        tableView.allowsSelection = false
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        tableView.sectionHeaderHeight = 0
        tableView.sectionFooterHeight = 0
        tableView.estimatedSectionHeaderHeight = 0
        tableView.estimatedSectionFooterHeight = 0
        tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        tableView.verticalScrollIndicatorInsets = .zero
        tableView.showsVerticalScrollIndicator = false
        tableView.alwaysBounceVertical = true
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(MessageHostCell.self, forCellReuseIdentifier: "MessageHostCell")
        view.addSubview(tableView)

        // 离线横幅浮在列表上方（系统导航栏之下）。
        view.addSubview(offlineBanner)

        refreshControl.tintColor = AppleUI.Role.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)

        footer.autoresizingMask = [.flexibleWidth]
        // 作为 tableFooterView 时必须走 frame 布局（Auto Layout 会把宽度算成 0）。
        footer.translatesAutoresizingMaskIntoConstraints = true

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            offlineBanner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            offlineBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            offlineBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    // MARK: 模型观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.hasAccount
            _ = self.model.activeAccount?.mid
            let state = self.model.biliMessages
            _ = state.items
            _ = state.system
            _ = state.unread
            _ = state.systemCursor
            _ = state.loaded
            _ = state.isLoading
            _ = state.error
            _ = self.wait.phase
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let state = model.biliMessages
        let hasAccount = model.hasAccount

        // 等待状态机：0–400ms 不显示 → 400ms–超时 骨架 → 超时 失败态。
        let pending = hasAccount && state.isLoading && state.items.isEmpty && state.system == nil
        let failed = hasAccount && state.error != nil && !state.isLoading
        let key = MobileWaitKey(pending: pending, failed: failed)
        if waitKey != key {
            waitKey = key
            wait.update(pending: pending, failed: failed)
        }
        let phase = wait.phase
        if lastPhase != phase {
            if phase == .failed { MobileHaptics.error() }
            lastPhase = phase
        }

        updateNavigationItems()
        updateMenu()

        let renderKey = makeRenderKey(phase: phase)
        if renderKey != lastRenderKey {
            lastRenderKey = renderKey
            rebuildSections(phase: phase)
            tableView.reloadData()
            updateRefreshAndFooter()
        }

        triggerInitialLoadIfNeeded()
    }

    private func triggerInitialLoadIfNeeded() {
        guard model.hasAccount, let mid = model.activeAccount?.mid else {
            loadRequestedForMid = nil
            return
        }
        guard model.coreState == .ready else { return }
        let state = model.biliMessages
        guard !state.loaded, !state.isLoading, loadRequestedForMid != mid else { return }
        loadRequestedForMid = mid
        Task { @MainActor [weak self] in
            await self?.model.loadBiliMessages()
        }
    }

    // MARK: 菜单（刷新 / 全部标为已读）

    private func updateMenu() {
        let hasAccount = model.hasAccount
        moreButton.isHidden = !hasAccount
        guard hasAccount else {
            moreButton.menu = nil
            navigationItem.rightBarButtonItem = nil
            return
        }
        if navigationItem.rightBarButtonItem == nil {
            navigationItem.rightBarButtonItem = UIBarButtonItem(customView: moreButton)
        }
        let state = model.biliMessages

        var actions: [UIMenuElement] = []
        if filter != nil {
            // 筛选态：菜单里给一个「看全部消息」出口（左侧是系统返回，不能占用）。
            let all = UIAction(title: "查看全部消息", image: UIImage(systemName: "tray.full")) { [weak self] _ in
                self?.clearFilter()
            }
            actions.append(all)
        }
        let refresh = UIAction(title: "刷新", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.model.loadBiliMessages(force: true)
            }
        }
        actions.append(refresh)
        if state.system?.isUnread == true, state.systemCursor > 0 {
            let markRead = UIAction(title: "全部标为已读", image: UIImage(systemName: "checkmark.circle")) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let ok = await self.model.markBiliSystemRead()
                    self.model.showToast(ok ? "已全部标为已读" : "操作失败，请重试")
                }
            }
            actions.append(markRead)
        }
        moreButton.menu = UIMenu(children: actions)
    }

    // MARK: 数据

    private var visibleRows: [BiliMessageItem] {
        let items = model.biliMessages.items
        let rows: [BiliMessageItem]
        switch filter {
        case .none:
            rows = items
        case .repliesAt:
            rows = items.filter { $0.kind == .reply || $0.kind == .at }
        case .likes:
            rows = items.filter { $0.kind == .like }
        }
        guard !deletedIDs.isEmpty else { return rows }
        return rows.filter { !deletedIDs.contains($0.id) }
    }

    private func isUnread(_ item: BiliMessageItem) -> Bool {
        item.isUnread && !readIDs.contains(item.id)
    }

    private var filterKey: String {
        switch filter {
        case .none: return "none"
        case .repliesAt: return "repliesAt"
        case .likes: return "likes"
        }
    }

    private func phaseKey(_ phase: MobileWaitPhase) -> String {
        switch phase {
        case .idle: return "idle"
        case .waiting: return "waiting"
        case .skeleton: return "skeleton"
        case .failed: return "failed"
        }
    }

    private func makeRenderKey(phase: MobileWaitPhase) -> String {
        var parts: [String] = []
        parts.append("auth:\(model.hasAccount)")
        guard model.hasAccount else { return parts.joined(separator: "|") }

        let state = model.biliMessages
        parts.append("phase:\(phaseKey(phase))")
        parts.append("filter:\(filterKey)")
        parts.append("err:\(state.error ?? "")")
        if let system = state.system {
            parts.append("sys:\(system.id)#\(system.isUnread)#\(system.name)#\(system.summary)#\(system.systemTitle ?? "")#\(system.time)")
        } else {
            parts.append("sys:-")
        }
        let rows = visibleRows
        parts.append(rows.map { item in
            "\(item.id)#\(isUnread(item))#\(item.kind.rawValue)#\(item.name)#\(item.summary)#\(item.time)#\(item.avatarURL?.absoluteString ?? "")"
        }.joined(separator: ";"))
        return parts.joined(separator: "|")
    }

    // MARK: 分区构建

    private func rebuildSections(phase: MobileWaitPhase) {
        var s0: [CellKind] = []
        var s1: [CellKind] = []
        let state = model.biliMessages

        if !model.hasAccount {
            s0 = [.loginGate]
        } else {
            switch phase {
            case .failed:
                if state.items.isEmpty && state.system == nil {
                    s0 = [.failureEmpty]
                } else {
                    // 已经有旧消息：失败只是一条轻提示，不清空列表。
                    s0 = [.banner]
                    if filter == nil {
                        s0.append(.entries)
                        if let system = state.system { s0.append(.system(system)) }
                    }
                    s1 = visibleRows.map { .row($0) }
                }
            case .skeleton:
                if filter == nil { s0 = [.entriesPlaceholder] }
                s1 = Array(repeating: .skeletonRow, count: 6)
            case .waiting:
                s0 = [.waiting]
            case .idle:
                let rows = visibleRows
                if rows.isEmpty {
                    if filter == nil { s0.append(.entries) }
                    s0.append(.empty)
                } else {
                    if filter == nil {
                        s0.append(.entries)
                        if let system = state.system { s0.append(.system(system)) }
                    }
                    s1 = rows.map { .row($0) }
                }
            }
        }
        sections = [s0, s1]
    }

    private func updateRefreshAndFooter() {
        if model.hasAccount {
            if tableView.refreshControl !== refreshControl {
                tableView.refreshControl = refreshControl
            }
        } else if tableView.refreshControl != nil {
            tableView.refreshControl = nil
        }

        let hasRows = sections.count > 1 && !sections[1].isEmpty
        if hasRows {
            footer.update(isLoading: false, hasMore: false, failed: false)
            // 页脚必须钉在内容底部：行数变化后重新挂一次，否则会停在第一行旁边。
            // 宽度也要等于表格宽度，否则「没有更多了」会被挤到屏幕左边。
            let width = max(tableView.bounds.width, 1)
            let signature = "\(sections[0].count)-\(sections[1].count)-\(Int(width))"
            if tableView.tableFooterView !== footer || footerSignature != signature {
                footer.frame = CGRect(x: 0, y: 0, width: width, height: 52)
                tableView.tableFooterView = nil
                tableView.tableFooterView = footer
                footerSignature = signature
            }
        } else if tableView.tableFooterView != nil {
            tableView.tableFooterView = nil
            footerSignature = ""
        }
    }

    // MARK: 交互

    private func setFilter(_ newFilter: Filter?) {
        guard filter != newFilter else { return }
        filter = newFilter
        applyModel()
        if !sections[1].isEmpty || sections[0].count > 1 {
            tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: false)
        }
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadBiliMessages(force: true)
            // 刷新完成：一次 success 触感（不叠加）。
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }

    /// 「重试」：立刻回到骨架态；`loadBiliMessages(force:)` 会用新的请求序号
    /// 覆盖上一次（旧结果回来时会被丢弃，不会叠请求）。
    private func retryMessages() {
        wait.retry()
        Task { @MainActor [weak self] in
            await self?.model.loadBiliMessages(force: true)
        }
    }

    /// 左滑删除：立即从列表移除 + 文字提示 + light 触感。
    private func delete(_ item: BiliMessageItem) {
        deletedIDs.insert(item.id)
        model.showToast("已删除")
        MobileHaptics.light()
        applyModel()
    }

    private func open(_ item: BiliMessageItem) {
        readIDs.insert(item.id)
        defer { applyModel() }
        guard let destination = item.destination else {
            model.showToast("暂无可打开的内容")
            return
        }
        switch destination {
        case .video(let bvid):
            openVideo(VideoItem(bvid: bvid))
        case .videoAID(let aid):
            guard !isResolvingVideo else { return }
            isResolvingVideo = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.isResolvingVideo = false }
                if let bvid = await self.model.resolveVideoBVID(aid: aid) {
                    self.openVideo(VideoItem(bvid: bvid))
                } else {
                    self.model.showToast("无法打开视频")
                }
            }
        case .season(let seasonID):
            push(MobileAnimeSeasonViewController(seasonID: seasonID))
        case .external(let url):
            UIApplication.shared.open(url)
        }
    }

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        MobileUIShell.shared.presentPlayer(video)
    }

    private func pushSystem(_ item: BiliMessageItem) {
        push(MessageSystemViewController(item: item))
    }

    private func pushNewFollowers() {
        push(MessageNewFollowersViewController())
    }

    private func push(_ viewController: UIViewController) {
        if let nav = navigationController {
            nav.pushViewController(viewController, animated: true)
        } else {
            let nav = UINavigationController(rootViewController: viewController)
            nav.modalPresentationStyle = .fullScreen
            present(nav, animated: true)
        }
    }

    // MARK: Cell 视图

    private func makeEmptyCellView() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let state = MessageStateView(
            icon: "bell.slash",
            title: "还没有新消息",
            message: "有人回复、@你或点赞时会出现在这里"
        )
        container.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: container.topAnchor, constant: 90),
            state.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -40),
        ])
        return container
    }

    private func makeFailureEmptyCellView() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let failure = FailureStateView(onRetry: { [weak self] in self?.retryMessages() })
        container.addSubview(failure)
        NSLayoutConstraint.activate([
            failure.topAnchor.constraint(equalTo: container.topAnchor, constant: 120),
            failure.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            failure.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            failure.heightAnchor.constraint(equalToConstant: 96),
            failure.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -24),
        ])
        return container
    }

    private func makeLoginGateCellView() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let gate = LoginGateView(
            icon: "bubble.left.and.bubble.right",
            title: "登录后查看消息",
            message: "登录后可同步回复、点赞和关注",
            showsAppMark: false,
            onLogin: { [weak self] in self?.model.presentLogin() }
        )
        container.addSubview(gate)
        NSLayoutConstraint.activate([
            gate.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            gate.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 28),
            gate.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -28),
        ])
        return container
    }
}

// MARK: - UITableViewDataSource / Delegate

extension MobileMessageViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard section < sections.count else { return 0 }
        return sections[section].count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "MessageHostCell", for: indexPath) as! MessageHostCell
        let kind = sections[indexPath.section][indexPath.row]

        switch kind {
        case .entries:
            let entries = MessageEntriesView(
                onRepliesAt: { [weak self] in self?.setFilter(.repliesAt) },
                onLikes: { [weak self] in self?.setFilter(.likes) },
                onNewFollowers: { [weak self] in self?.pushNewFollowers() }
            )
            cell.install(entries)
        case .entriesPlaceholder:
            cell.install(MessageEntriesPlaceholderView())
        case .system(let item):
            let row = MessageRowView(
                item: item,
                isUnread: item.isUnread,
                showsDivider: !visibleRows.isEmpty,
                onTap: { [weak self] in self?.pushSystem(item) }
            )
            cell.install(row)
        case .row(let item):
            let rows = visibleRows
            let row = MessageRowView(
                item: item,
                isUnread: isUnread(item),
                showsDivider: item.id != rows.last?.id,
                onTap: { [weak self] in self?.open(item) }
            )
            cell.install(row)
        case .banner:
            cell.install(FailureBannerView(onRetry: { [weak self] in self?.retryMessages() }))
        case .failureEmpty:
            cell.install(makeFailureEmptyCellView())
        case .empty:
            cell.install(makeEmptyCellView())
        case .waiting:
            let blank = UIView()
            blank.translatesAutoresizingMaskIntoConstraints = false
            cell.install(blank)
        case .skeletonRow:
            cell.install(MessageSkeletonRowView())
        case .loginGate:
            cell.install(makeLoginGateCellView())
        }
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard indexPath.section < sections.count, indexPath.row < sections[indexPath.section].count else { return 0 }
        switch sections[indexPath.section][indexPath.row] {
        case .entries, .entriesPlaceholder:
            return 91
        case .waiting:
            return 40
        case .banner:
            return 36
        case .skeletonRow:
            return 66
        case .loginGate:
            return 520
        case .system, .row, .failureEmpty, .empty:
            return UITableView.automaticDimension
        }
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        0
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        0
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        nil
    }

    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        nil
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        guard indexPath.section < sections.count, indexPath.row < sections[indexPath.section].count else { return nil }
        guard case .row(let item) = sections[indexPath.section][indexPath.row] else { return nil }
        let action = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            self?.delete(item)
            completion(true)
        }
        action.backgroundColor = .systemRed
        let configuration = UISwipeActionsConfiguration(actions: [action])
        configuration.performsFirstActionWithFullSwipe = false
        return configuration
    }
}
