import UIKit

/// 媒体库列表页基类（我的投稿 / 历史记录 / 稍后再看 / 收藏与播放列表 / 收藏夹 / 我的关注 / UP 空间）：
/// 统一的滚动容器、内边距、下拉刷新、登录门槛、错误/空态重建、无限滚动页脚与底部附加条。
class LibraryListPageController: UIViewController, UIScrollViewDelegate {

    let shell = MobileUIShell.shared
    var model: AppModel { shell.model }

    let scrollView = UIScrollView()
    let refreshControl = UIRefreshControl()
    let contentStack = UIStackView()

    private let gateView = LibraryLoginPromptView()
    private let bottomBarHost = UIView()
    private var bottomBarHeight: NSLayoutConstraint?
    private var lastSignature = "\u{0}"
    private var lastNavSignature = "\u{0}"
    private var lastTitle: String?
    private var didArm = false

    // MARK: - 子类钩子

    var requiresAccount: Bool { false }
    var loginTitle: String { "" }
    var loginMessage: String { "" }
    var horizontalInset: CGFloat { 16 }
    var stackSpacing: CGFloat { 16 }
    var stackAlignment: UIStackView.Alignment { .fill }
    var pageTitle: String { "" }

    /// 内容签名：变化时重建 contentStack。
    func currentSignature() -> String { "" }
    /// 根据当前状态生成内容视图。
    func buildContent() -> [UIView] { [] }
    /// 导航栏右侧按钮签名：变化时调用 `updateNavigationItems()`。
    func navigationSignature() -> String { "" }
    func updateNavigationItems() {}
    func updateBottomBar() {}
    func refreshPage() async {}

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.largeTitleDisplayMode = .inline
        setupViews()
        armModel()
        apply()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        apply()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        triggerVisibleFooters()
    }

    // MARK: - 构建

    private func setupViews() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.delegate = self
        view.addSubview(scrollView)

        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = stackAlignment
        contentStack.spacing = stackSpacing
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        bottomBarHost.translatesAutoresizingMaskIntoConstraints = false
        bottomBarHost.isHidden = true
        bottomBarHost.clipsToBounds = true
        view.addSubview(bottomBarHost)
        let height = bottomBarHost.heightAnchor.constraint(equalToConstant: 0)
        height.isActive = true
        bottomBarHeight = height

        gateView.translatesAutoresizingMaskIntoConstraints = false
        gateView.isHidden = true
        gateView.configure(title: loginTitle, message: loginMessage) { [weak self] in
            self?.model.presentLogin()
        }
        view.addSubview(gateView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomBarHost.topAnchor),

            bottomBarHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBarHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBarHost.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: horizontalInset),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -horizontalInset),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: horizontalInset),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -horizontalInset * 2),

            gateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            gateView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            gateView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            gateView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    // MARK: - 应用状态

    func apply() {
        let title = pageTitle
        if lastTitle != title {
            lastTitle = title
            navigationItem.title = title
        }

        let gated = requiresAccount && !model.hasAccount
        gateView.isHidden = !gated
        scrollView.isHidden = gated

        if gated {
            if lastSignature != "gate" {
                lastSignature = "gate"
                clearContent()
            }
        } else {
            let signature = currentSignature() + "|p:\(progressToken())"
            if signature != lastSignature {
                lastSignature = signature
                rebuildContent()
            }
        }

        updateBottomBar()

        let navSignature = (gated ? "gate|" : "") + navigationSignature()
        if navSignature != lastNavSignature {
            lastNavSignature = navSignature
            updateNavigationItems()
        }
    }

    /// 继续观看进度（PlaybackProgressStore 是 @Observable）：有变化时让封面进度条跟着刷新。
    private func progressToken() -> String {
        let marks = model.playbackProgress.marks
        guard !marks.isEmpty else { return "0" }
        var latest = 0.0
        for mark in marks.values {
            latest = max(latest, mark.updatedAt.timeIntervalSince1970)
        }
        return String(latest)
    }

    private func clearContent() {
        for sub in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
    }

    private func rebuildContent() {
        clearContent()
        for sub in buildContent() {
            contentStack.addArrangedSubview(sub)
        }
        view.setNeedsLayout()
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.view.layoutIfNeeded()
            self.triggerVisibleFooters()
        }
    }

    // MARK: - 底部附加条

    /// 在底部安全区上方显示 / 隐藏一条附加栏（收藏夹多选操作栏）。
    func setBottomBar(_ bar: UIView?, height: CGFloat) {
        if let bar {
            if bar.superview !== bottomBarHost {
                bottomBarHost.subviews.forEach { $0.removeFromSuperview() }
                bottomBarHost.addSubview(bar)
                bar.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([
                    bar.topAnchor.constraint(equalTo: bottomBarHost.topAnchor),
                    bar.leadingAnchor.constraint(equalTo: bottomBarHost.leadingAnchor),
                    bar.trailingAnchor.constraint(equalTo: bottomBarHost.trailingAnchor),
                    bar.heightAnchor.constraint(equalToConstant: height),
                ])
            }
        } else {
            bottomBarHost.subviews.forEach { $0.removeFromSuperview() }
        }
        let target: CGFloat = bar == nil ? 0 : height
        guard bottomBarHeight?.constant != target else { return }
        bottomBarHeight?.constant = target
        bottomBarHost.isHidden = bar == nil
        view.setNeedsLayout()
    }

    // MARK: - 刷新

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refreshPage()
            self.refreshControl.endRefreshing()
        }
    }

    // MARK: - 无限滚动页脚

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        triggerVisibleFooters()
    }

    func triggerVisibleFooters() {
        guard scrollView.bounds.height > 0 else { return }
        let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height - scrollView.adjustedContentInset.bottom
        for case let footer as InfiniteFooterView in contentStack.arrangedSubviews {
            let rect = footer.convert(footer.bounds, to: scrollView)
            if rect.minY <= visibleBottom + 200 {
                footer.triggerIfNeeded()
            }
        }
    }

    // MARK: - 交互

    func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }

    /// 系统的 confirmationDialog（iPhone 为 action sheet：标题可见 + 红色动作 + 取消）。
    func presentConfirm(
        title: String,
        message: String,
        actionTitle: String,
        onConfirm: @escaping () -> Void
    ) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: actionTitle, style: .destructive) { _ in onConfirm() })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - 模型观察

    private func armModel() {
        guard !didArm else { return }
        didArm = true
        armObservation()
    }

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            self.readModel()
        }, onChange: { [weak self] in
            self?.armObservation()
            self?.apply()
        })
    }

    private func readModel() {
        let m = model
        _ = m.hasAccount
        _ = m.myUploads
        _ = m.isLoadingMyUploads
        _ = m.myUploadsError
        _ = m.uploadsPager.isLoadingMore
        _ = m.uploadsPager.hasMore
        _ = m.uploadsPager.failed
        _ = m.history
        _ = m.isLoadingHistory
        _ = m.historyError
        _ = m.historyPaused
        _ = m.historyPager.isLoadingMore
        _ = m.historyPager.hasMore
        _ = m.historyPager.failed
        _ = m.laterVideos
        _ = m.isLoadingLater
        _ = m.laterError
        _ = m.laterPager.isLoadingMore
        _ = m.laterPager.hasMore
        _ = m.laterPager.failed
        _ = m.favoriteFolders
        _ = m.isLoadingPlaylists
        _ = m.playlistsError
        _ = m.selectedFolder
        _ = m.folderVideos
        _ = m.isLoadingFolderVideos
        _ = m.folderError
        _ = m.folderPager.isLoadingMore
        _ = m.folderPager.hasMore
        _ = m.folderPager.failed
        _ = m.followTags
        _ = m.followTagsError
        _ = m.followSearchInput
        _ = m.followSearchKeyword
        _ = m.selectedFollowTagID
        _ = m.followingUPs
        _ = m.isLoadingFollowing
        _ = m.followingError
        _ = m.followingPager.isLoadingMore
        _ = m.followingPager.hasMore
        _ = m.followingPager.failed
        _ = m.activeUP
        _ = m.upVideos
        _ = m.isLoadingUP
        _ = m.upError
        _ = m.isUpFollowBusy
        _ = m.upPager.isLoadingMore
        _ = m.upPager.hasMore
        _ = m.upPager.failed
        _ = m.playbackProgress.marks
    }
}
