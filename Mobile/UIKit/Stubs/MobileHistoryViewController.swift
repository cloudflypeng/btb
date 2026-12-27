import UIKit

/// 历史记录（MobileHistoryView(hidesTabBar: true) 的 UIKit 版）：原生导航栏 inline 标题「历史记录」，
/// 右上菜单（暂停 / 恢复记录历史、清空历史记录）；暂停提示条；每行长按删除这条记录；无限滚动。
final class MobileHistoryViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private var model: AppModel { MobileUIShell.shared.model }
    private let table = UITableView(frame: .zero, style: .plain)
    private let gate = LibraryLoginPromptView()
    private let refresh = UIRefreshControl()
    private let footer = InfiniteFooterView()
    private let footerHost = UIView()
    private var videos: [VideoItem] = []
    private var active = false
    private var observing = false
    private var paging = false
    private var accountID: Int64?
    private var headerState: HeaderState?
    private var menuPaused: Bool?

    private struct HeaderState: Equatable {
        let error: String?
        let empty: Bool
        let loading: Bool
        let paused: Bool
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "历史记录"
        navigationItem.largeTitleDisplayMode = .inline
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.showsVerticalScrollIndicator = false
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 90
        table.isPrefetchingEnabled = false
        table.register(HistoryCell.self, forCellReuseIdentifier: "history")
        table.dataSource = self
        table.delegate = self
        refresh.addTarget(self, action: #selector(refreshHistory), for: .valueChanged)
        table.refreshControl = refresh
        footerHost.addFilling(footer, insets: UIEdgeInsets(top: 0, left: 16, bottom: 16, right: 16))
        footer.update(isLoading: false, hasMore: true, failed: false)
        footer.onLoadMore = { [weak self] in self?.requestPage() }
        gate.configure(title: "登录后查看历史", message: LoginCopy.syncFavoritesAndHistory) { [weak self] in
            self?.model.presentLogin()
        }
        view.addSubview(table)
        view.addSubview(gate)
        table.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            gate.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            gate.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            gate.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            gate.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        active = true
        render()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        checkFooter()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        active = false
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        sizeHeader()
        checkFooter()
    }

    @objc private func refreshHistory() {
        Task {
            await model.loadHistoryVideos(force: true)
            await model.loadHistoryStatus(force: true)
            refresh.endRefreshing()
        }
    }

    private func render() {
        guard active else { return }
        if !observing {
            observing = true
            observeModel({ [weak self] in
                guard let m = self?.model else { return }
                _ = m.activeAccount?.mid
                _ = m.history
                _ = m.historyLoaded
                _ = m.historyPaused
                _ = m.historyError
                _ = m.isLoadingHistory
                _ = m.historyPager.hasMore
                _ = m.historyPager.failed
                _ = m.historyPager.isLoadingMore
                _ = m.playbackProgress.marks
            }, onChange: { [weak self] in
                self?.observing = false
                self?.render()
            })
        }
        gate.isHidden = model.hasAccount
        table.isHidden = !model.hasAccount
        if accountID != model.activeAccount?.mid {
            accountID = model.activeAccount?.mid
            if model.hasAccount {
                Task { [weak self] in
                    guard let self else { return }
                    await self.model.loadHistoryVideos()
                    await self.model.loadHistoryStatus()
                }
            }
        }
        let old = videos
        videos = model.hasAccount ? model.history : []
        let paused = videos.isEmpty ? nil : Optional(model.historyPaused)
        if paused != menuPaused {
            menuPaused = paused
            updateNavigationItems()
        }
        let initialLoad = !model.historyLoaded && model.historyError == nil
        let state = HeaderState(error: model.historyError, empty: videos.isEmpty,
                                loading: videos.isEmpty && (initialLoad || model.isLoadingHistory), paused: paused == true)
        UIView.performWithoutAnimation {
            if state != headerState {
                headerState = state
                updateHeader(state)
            }
            if old.count != videos.count {
                if !old.isEmpty && videos.count > old.count && videos.starts(with: old) {
                    table.insertRows(at: (old.count..<videos.count).map { IndexPath(row: $0, section: 0) }, with: .none)
                } else {
                    table.reloadData()
                }
            }
            for case let cell as HistoryCell in table.visibleCells {
                if let index = table.indexPath(for: cell)?.row, videos.indices.contains(index) {
                    bind(cell, to: videos[index])
                }
            }
            if videos.isEmpty {
                if table.tableFooterView != nil { table.tableFooterView = nil }
            } else if table.tableFooterView == nil {
                footerHost.frame = CGRect(x: 0, y: 0, width: table.bounds.width, height: 68)
                table.tableFooterView = footerHost
            }
            let pager = model.historyPager
            let loading = model.isLoadingHistory || pager.isLoadingMore
            if loading != footer.isLoading || pager.hasMore != footer.hasMore || pager.failed != footer.failed {
                footer.update(isLoading: loading, hasMore: pager.hasMore, failed: pager.failed)
            }
        }
        view.setNeedsLayout()
    }

    private func updateHeader(_ state: HeaderState) {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.isLayoutMarginsRelativeArrangement = true
        stack.insetsLayoutMarginsFromSafeArea = false
        stack.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        if let error = state.error {
            stack.addArrangedSubview(ErrorBannerView(text: error) { [weak self] in
                Task { await self?.model.loadHistoryVideos(force: true) }
            })
        }
        if state.loading {
            stack.addArrangedSubview(LibraryLoadingView())
        } else if state.empty {
            stack.addArrangedSubview(LibraryEmptyHintView(icon: "clock.arrow.circlepath", title: "还没有观看记录"))
        } else if state.paused {
            stack.addArrangedSubview(LibraryPausedBannerView())
        }
        let header = stack.arrangedSubviews.isEmpty ? UIView() : stack
        header.frame = CGRect(x: 0, y: 0, width: table.bounds.width, height: 16)
        table.tableHeaderView = header
        sizeHeader()
    }

    private func sizeHeader() {
        guard let header = table.tableHeaderView as? UIStackView, table.bounds.width > 32 else { return }
        let target = CGSize(width: table.bounds.width, height: UIView.layoutFittingCompressedSize.height)
        let height = ceil(header.systemLayoutSizeFitting(target, withHorizontalFittingPriority: .required,
                                                        verticalFittingPriority: .fittingSizeLevel).height)
        guard header.frame.height != height else { return }
        header.frame.size.height = height
        table.tableHeaderView = header
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { checkFooter() }

    private func checkFooter() {
        guard active, !paging, !model.historyPager.failed, !model.isLoadingHistory,
              !model.historyPager.isLoadingMore, model.historyPager.hasMore, table.window != nil, !table.isHidden, !videos.isEmpty,
              table.bounds.height > 0, table.tableFooterView != nil, footerHost.frame.minY > 0 else { return }
        let bottom = table.bounds.maxY - table.adjustedContentInset.bottom
        if footerHost.frame.minY <= bottom + 200 && footerHost.frame.maxY > table.bounds.minY {
            footer.triggerIfNeeded()
        }
    }

    private func requestPage() {
        guard active, !paging else { return }
        paging = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.paging = false }
            guard self.active, self.table.window != nil else { return }
            await self.model.loadMoreHistory()
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { videos.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "history", for: indexPath) as! HistoryCell
        bind(cell, to: videos[indexPath.row])
        return cell
    }

    private func bind(_ cell: HistoryCell, to video: VideoItem) {
        cell.configure(video, fraction: model.playbackProgress.fraction(for: video.bvid)) {
            LibraryVideoCell(video: video, menuProvider: { [weak self] in self?.deleteMenu(for: video) },
                             onTap: { [weak self] in
                self?.model.prefetchPlayback(video)
                MobileUIShell.shared.presentPlayer(video)
            })
        }
    }

    private func updateNavigationItems() {
        guard model.hasAccount, !model.history.isEmpty else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let paused = model.historyPaused
        let toggle = UIAction(
            title: paused ? "恢复记录历史" : "暂停记录历史",
            image: UIImage(systemName: paused ? "play.circle" : "pause.circle")
        ) { [weak self] _ in
            guard let self else { return }
            Task {
                do {
                    try await self.model.setHistoryPaused(!self.model.historyPaused)
                } catch {
                    self.model.showToast("设置失败：\(error.localizedDescription)")
                }
            }
        }
        let clear = UIAction(title: "清空历史记录", attributes: .destructive) { [weak self] _ in
            self?.confirmClearHistory()
        }
        let image = UIImage(
            systemName: "ellipsis.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        )
        let item = UIBarButtonItem(image: image, menu: UIMenu(children: [toggle, clear]))
        item.tintColor = AppThemeUI.text
        navigationItem.rightBarButtonItem = item
    }

    private func confirmClearHistory() {
        let alert = UIAlertController(
            title: "清空全部历史记录？",
            message: "此操作会删除账号下的全部观看记录，无法撤销。",
            preferredStyle: .actionSheet
        )
        alert.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        alert.addAction(UIAlertAction(title: "清空历史", style: .destructive) { [weak self] _ in
            guard let self else { return }
            Task {
                do {
                    try await self.model.clearHistory()
                } catch {
                    self.model.showToast("清空失败：\(error.localizedDescription)")
                }
            }
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func deleteMenu(for video: VideoItem) -> UIMenu {
        UIMenu(children: [
            UIAction(title: "删除这条记录", attributes: .destructive) { [weak self] _ in
                guard let self else { return }
                Task {
                    do {
                        try await self.model.deleteHistoryEntry(video)
                    } catch {
                        self.model.showToast("删除失败：\(error.localizedDescription)")
                    }
                }
            },
        ])
    }
}

private final class HistoryCell: UITableViewCell {
    private var video: VideoItem?
    private var fraction: Double = 0
    private var row: LibraryVideoCell?

    func configure(_ video: VideoItem, fraction: Double, makeRow: () -> LibraryVideoCell) {
        if self.video == video {
            if self.fraction != fraction {
                self.fraction = fraction
                row?.content?.thumbnail?.updateProgress(fraction)
            }
            return
        }
        self.video = video
        self.fraction = fraction
        selectionStyle = .none
        backgroundColor = .clear
        row?.removeFromSuperview()
        let next = makeRow()
        row = next
        contentView.addFilling(next, insets: UIEdgeInsets(top: 0, left: 16, bottom: 16, right: 16))
    }
}
