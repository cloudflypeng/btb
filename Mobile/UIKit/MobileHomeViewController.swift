import UIKit

/// 首页（UIKit 版）：顶栏（头像 + 系统搜索条）→ hero 卡（今日热门第 1 名）
/// → 四个分区（精选视频 / 最新视频 / 热门排行榜 / 关注更新）。
final class MobileHomeViewController: UIViewController {

    // MARK: 依赖

    private let shell: MobileUIShell
    private var model: AppModel { shell.model }
    private let sections = MobileHomeSectionsModel()
    private let featuredWait = MobileWaitMachine()

    init(shell: MobileUIShell) {
        self.shell = shell
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 视图

    private let topBar = UIView()
    private let avatarControl = HomeActionControl()
    private let avatarHost = UIView()
    private let searchContainer = UIView()
    private let searchBar = UISearchBar()

    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private let heroContainer = UIView()

    private let featuredBlock = HomeSectionBlockView(section: .featured)
    private let latestBlock = HomeSectionBlockView(section: .latest)
    private let rankingBlock = HomeSectionBlockView(section: .ranking)
    private let followBlock = HomeSectionBlockView(section: .follow)

    // MARK: 状态

    private var requestedLoad = false
    private var currentAvatarURL: URL?
    private var heroSignature = "\u{0}"
    private var waitTrackers: [String: WaitTracker] = [:]

    private struct WaitTracker {
        var key: MobileWaitKey?
        var phase: MobileWaitPhase = .idle
    }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.bg
        buildTopBar()
        buildScroll()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: 构建

    private func buildTopBar() {
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        avatarControl.isAccessibilityElement = true
        avatarControl.accessibilityTraits = .button
        avatarControl.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if self.model.activeAccount != nil {
                self.shell.root?.showTab(.profile)
            } else {
                self.model.presentLogin()
            }
        }, for: .touchUpInside)
        topBar.addSubview(avatarControl)

        avatarHost.translatesAutoresizingMaskIntoConstraints = false
        avatarHost.isUserInteractionEnabled = false
        avatarControl.addSubview(avatarHost)

        searchContainer.translatesAutoresizingMaskIntoConstraints = false
        searchContainer.backgroundColor = AppleUI.cardInset
        searchContainer.layer.cornerRadius = AppleUI.Radius.searchBar
        searchContainer.layer.cornerCurve = .continuous
        searchContainer.clipsToBounds = true
        searchContainer.isAccessibilityElement = true
        searchContainer.accessibilityLabel = "搜索"
        searchContainer.accessibilityTraits = .button
        let tap = UITapGestureRecognizer(target: self, action: #selector(openSearch))
        searchContainer.addGestureRecognizer(tap)
        topBar.addSubview(searchContainer)

        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "搜索视频、番剧或up主"
        searchBar.searchTextField.backgroundColor = .clear
        searchBar.searchTextField.borderStyle = .none
        searchBar.searchTextField.textColor = .label
        searchBar.searchTextField.leftView?.tintColor = .secondaryLabel
        searchBar.isUserInteractionEnabled = false
        searchBar.backgroundImage = UIImage()
        searchBar.setPositionAdjustment(UIOffset(horizontal: -12, vertical: 0), for: .search)
        searchBar.searchTextPositionAdjustment = UIOffset(horizontal: 6, vertical: 0)
        searchContainer.addSubview(searchBar)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 46),

            avatarControl.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            avatarControl.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            avatarControl.widthAnchor.constraint(equalToConstant: 44),
            avatarControl.heightAnchor.constraint(equalToConstant: 44),

            avatarHost.centerXAnchor.constraint(equalTo: avatarControl.centerXAnchor),
            avatarHost.centerYAnchor.constraint(equalTo: avatarControl.centerYAnchor),
            avatarHost.widthAnchor.constraint(equalToConstant: 34),
            avatarHost.heightAnchor.constraint(equalToConstant: 34),

            searchContainer.leadingAnchor.constraint(equalTo: avatarControl.trailingAnchor, constant: 10),
            searchContainer.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            searchContainer.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            searchContainer.heightAnchor.constraint(equalToConstant: 36),

            searchBar.leadingAnchor.constraint(equalTo: searchContainer.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: searchContainer.trailingAnchor),
            searchBar.centerYAnchor.constraint(equalTo: searchContainer.centerYAnchor),
            searchBar.heightAnchor.constraint(equalToConstant: 36),
        ])
    }

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        refreshControl.tintColor = AppleUI.accent
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = AppleUI.Metric.blockGap
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        heroContainer.translatesAutoresizingMaskIntoConstraints = false
        heroContainer.isHidden = true
        heroContainer.clipsToBounds = false

        contentStack.addArrangedSubview(heroContainer)
        contentStack.addArrangedSubview(featuredBlock)
        contentStack.addArrangedSubview(latestBlock)
        contentStack.addArrangedSubview(rankingBlock)
        contentStack.addArrangedSubview(followBlock)

        let blocks: [UIView] = [heroContainer, featuredBlock, latestBlock, rankingBlock, followBlock]
        for block in blocks {
            NSLayoutConstraint.activate([
                block.leadingAnchor.constraint(equalTo: contentStack.leadingAnchor),
                block.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            ])
        }

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppleUI.Metric.contentBottomInset),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),
        ])

        featuredBlock.onOpen = { [weak self] in self?.openSection(.featured) }
        latestBlock.onOpen = { [weak self] in self?.openSection(.latest) }
        rankingBlock.onOpen = { [weak self] in self?.openSection(.ranking) }
        followBlock.onOpen = { [weak self] in self?.openSection(.follow) }
    }

    // MARK: 交互

    @objc private func openSearch() {
        guard let navigationController else { return }
        shell.root?.pushSearch(from: navigationController)
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.sections.refresh(model: self.model)
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }

    private func openSection(_ section: MobileHomeSection) {
        guard let navigationController else { return }
        let entries: [MobileHomeEntry]
        switch section {
        case .featured: entries = Array(model.videos.prefix(8)).map { MobileHomeEntry(video: $0) }
        case .latest: entries = sections.latest
        case .ranking: entries = sections.ranking
        case .follow: entries = sections.follow
        }
        let list = MobileHomeSectionListViewController(section: section, entries: entries, shell: shell)
        navigationController.pushViewController(list, animated: true)
    }

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.videos
            _ = self.model.isLoading
            _ = self.model.errorMessage
            _ = self.model.hasAccount
            _ = self.model.activeAccount?.avatarURL
            _ = self.sections.latest
            _ = self.sections.ranking
            _ = self.sections.follow
            _ = self.sections.heroAttention
            _ = self.sections.latestPending
            _ = self.sections.latestFailed
            _ = self.sections.rankingPending
            _ = self.sections.rankingFailed
            _ = self.sections.followPending
            _ = self.sections.followFailed
            _ = self.sections.latestWait.phase
            _ = self.sections.rankingWait.phase
            _ = self.sections.followWait.phase
            _ = self.featuredWait.phase
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func syncWait(_ name: String, machine: MobileWaitMachine, pending: Bool, failed: Bool) {
        let key = MobileWaitKey(pending: pending, failed: failed)
        var tracker = waitTrackers[name] ?? WaitTracker()
        if tracker.key != key {
            tracker.key = key
            machine.update(pending: pending, failed: failed)
        }
        let phase = machine.phase
        if tracker.phase != phase {
            if phase == .failed {
                MobileHaptics.error()
            }
            tracker.phase = phase
        }
        waitTrackers[name] = tracker
    }

    private func applyModel() {
        // 1. 等待状态机
        let featuredPending = model.isLoading
        let featuredFailed = model.errorMessage != nil
        syncWait("featured", machine: featuredWait, pending: featuredPending, failed: featuredFailed)

        syncWait("latest", machine: sections.latestWait,
                 pending: sections.latestPending, failed: sections.latestFailed)

        syncWait("ranking", machine: sections.rankingWait,
                 pending: sections.rankingPending, failed: sections.rankingFailed)

        let followPending = model.hasAccount ? sections.followPending : false
        let followFailed = model.hasAccount ? sections.followFailed : false
        syncWait("follow", machine: sections.followWait, pending: followPending, failed: followFailed)

        // 2. 顶栏头像
        applyAvatar(url: model.activeAccount?.avatarURL)

        // 3. Hero
        applyHero()

        // 4. 四个分区
        let featuredEntries = Array(model.videos.prefix(8)).map { MobileHomeEntry(video: $0) }
        applySection(featuredBlock, phase: featuredWait.phase, entries: featuredEntries,
                     hasContent: !featuredEntries.isEmpty,
                     retry: { [weak self] in
                         guard let self else { return }
                         Task { await self.model.loadHome() }
                     })

        applySection(latestBlock, phase: sections.latestWait.phase, entries: sections.latest,
                     hasContent: !sections.latest.isEmpty,
                     retry: { [weak self] in
                         guard let self else { return }
                         Task { await self.sections.loadLatest(model: self.model) }
                     })

        applySection(rankingBlock, phase: sections.rankingWait.phase, entries: sections.ranking,
                     hasContent: !sections.ranking.isEmpty,
                     retry: { [weak self] in
                         guard let self else { return }
                         Task { await self.sections.loadRanking(model: self.model) }
                     })

        applySection(followBlock, phase: sections.followWait.phase, entries: sections.follow,
                     hasContent: true,
                     retry: { [weak self] in
                         guard let self else { return }
                         Task { await self.sections.loadFollow(model: self.model) }
                     })

        // 5. 核心就绪后拉分区（只触发一次）。
        if model.coreState == .ready, !requestedLoad {
            requestedLoad = true
            Task { [weak self] in
                guard let self else { return }
                await self.sections.loadAll(model: self.model)
            }
        }
    }

    private func applyAvatar(url: URL?) {
        guard url != currentAvatarURL || avatarHost.subviews.isEmpty else { return }
        currentAvatarURL = url
        avatarHost.subviews.forEach { $0.removeFromSuperview() }
        if let url {
            let avatar = AvatarImageView(url: url, size: 34)
            avatarHost.addSubview(avatar)
            NSLayoutConstraint.activate([
                avatar.centerXAnchor.constraint(equalTo: avatarHost.centerXAnchor),
                avatar.centerYAnchor.constraint(equalTo: avatarHost.centerYAnchor),
            ])
            avatarControl.accessibilityLabel = "我的主页"
        } else {
            let circle = UIView()
            circle.translatesAutoresizingMaskIntoConstraints = false
            circle.backgroundColor = AppleUI.cardInset
            circle.layer.cornerRadius = 17
            circle.isUserInteractionEnabled = false
            let icon = UIImageView(image: UIImage(
                systemName: "person",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            ))
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.tintColor = AppleUI.label3
            icon.contentMode = .center
            circle.addSubview(icon)
            avatarHost.addSubview(circle)
            NSLayoutConstraint.activate([
                circle.centerXAnchor.constraint(equalTo: avatarHost.centerXAnchor),
                circle.centerYAnchor.constraint(equalTo: avatarHost.centerYAnchor),
                circle.widthAnchor.constraint(equalToConstant: 34),
                circle.heightAnchor.constraint(equalToConstant: 34),
                icon.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
                icon.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            ])
            avatarControl.accessibilityLabel = "登录"
        }
    }

    private func applyHero() {
        // hero：优先「特别关注」的更新，没有特别关注（或未登录）时回落到一条普通推荐。
        let hero = sections.heroAttention.first ?? sections.ranking.first
        let signature: String
        if let hero {
            signature = "\(hero.id)|\(hero.video.title)|\(hero.subtitle)|\(hero.video.durationText)|\(hero.video.coverURL?.absoluteString ?? "")"
        } else {
            signature = ""
        }
        guard signature != heroSignature else { return }
        heroSignature = signature
        heroContainer.subviews.forEach { $0.removeFromSuperview() }
        if let hero {
            let card = HomeHeroCardView(entry: hero) { [weak self] in
                self?.openVideo(hero.video)
            }
            heroContainer.addFilling(card)
            heroContainer.isHidden = false
        } else {
            heroContainer.isHidden = true
        }
    }

    private func applySection(
        _ block: HomeSectionBlockView,
        phase: MobileWaitPhase,
        entries: [MobileHomeEntry],
        hasContent: Bool,
        retry: @escaping () -> Void
    ) {
        let isFollow = block.section == .follow
        let hasAccount = model.hasAccount
        let entriesKey = entries.map { "\($0.id)#\($0.viewText)#\($0.rank ?? 0)" }.joined(separator: ",")
        let phaseKey: String
        switch phase {
        case .idle: phaseKey = "idle"
        case .waiting: phaseKey = "waiting"
        case .skeleton: phaseKey = "skeleton"
        case .failed: phaseKey = "failed"
        }
        let signature = "\(phaseKey)|\(hasContent)|\(isFollow ? hasAccount : true)|\(entriesKey)"
        guard signature != block.bodySignature else { return }
        block.bodySignature = signature

        let body: UIView
        switch phase {
        case .failed:
            if hasContent {
                let stack = UIStackView()
                stack.axis = .vertical
                stack.spacing = 0
                stack.alignment = .fill
                stack.addArrangedSubview(FailureBannerView(onRetry: retry))
                stack.addArrangedSubview(makeSectionContent(section: block.section, entries: entries, hasAccount: hasAccount))
                body = stack
            } else {
                let container = UIView()
                container.translatesAutoresizingMaskIntoConstraints = false
                container.heightAnchor.constraint(equalToConstant: 120).isActive = true
                let state = FailureStateView(onRetry: retry)
                container.addFilling(state)
                body = container
            }
        case .skeleton:
            body = HomeRailSkeletonView()
        case .waiting:
            let spacer = UIView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 40).isActive = true
            body = spacer
        case .idle:
            body = makeSectionContent(section: block.section, entries: entries, hasAccount: hasAccount)
        }
        block.setBody(body)
    }

    private func makeSectionContent(section: MobileHomeSection, entries: [MobileHomeEntry], hasAccount: Bool) -> UIView {
        if section == .follow, !hasAccount {
            let prompt = HomeLoginPromptCardView { [weak self] in
                self?.model.presentLogin()
            }
            return HomeRailScrollView(items: [prompt])
        }
        if entries.isEmpty {
            return HomeEmptyRowView()
        }
        let cards = entries.map { entry in
            HomeRailCardView(entry: entry) { [weak self] in
                self?.openVideo(entry.video)
            }
        }
        return HomeRailScrollView(items: cards)
    }
}

// MARK: - 分区模块

/// 一个分区：标题行（高 44）+ 20 间距 + 内容区（由控制器按等待状态替换）。
final class HomeSectionBlockView: UIView {
    let section: MobileHomeSection
    var onOpen: (() -> Void)?
    private let header: HomeSectionHeaderView
    private let bodyHost = UIView()
    private var bodyView: UIView?
    var bodySignature = "\u{0}"

    init(section: MobileHomeSection) {
        self.section = section
        self.header = HomeSectionHeaderView(title: section.title) {}
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = false

        header.onTap { [weak self] in self?.onOpen?() }
        addSubview(header)

        bodyHost.translatesAutoresizingMaskIntoConstraints = false
        bodyHost.clipsToBounds = false
        addSubview(bodyHost)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor),
            header.leadingAnchor.constraint(equalTo: leadingAnchor),
            header.trailingAnchor.constraint(equalTo: trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: AppleUI.Metric.sectionTitleH),

            bodyHost.topAnchor.constraint(equalTo: header.bottomAnchor, constant: AppleUI.Metric.sectionGap),
            bodyHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            bodyHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            bodyHost.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setBody(_ view: UIView) {
        bodyView?.removeFromSuperview()
        bodyView = view
        view.translatesAutoresizingMaskIntoConstraints = false
        bodyHost.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: bodyHost.topAnchor),
            view.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
        ])
    }
}
