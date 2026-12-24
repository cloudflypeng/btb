import UIKit

/// 首页（UIKit 版）：顶栏（头像 + 搜索）→ hero 轮播（全宽出血）
/// → 三个分区（推荐视频 / 热门视频 / 订阅更新），每个分区一个横向货架。
///
/// 整页是 `UICollectionView` + compositional layout：
/// - section 0：hero 轮播（出血铺满，下面跟分页点）
/// - section 1...3：分区标题行 + 横向货架
final class MobileHomeViewController: UIViewController {

    // MARK: 依赖

    private let shell: MobileUIShell
    private var model: AppModel { shell.model }
    private let shelves = MobileHomeShelfModel()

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

    private var collectionView: UICollectionView!
    private let refreshControl = UIRefreshControl()

    // MARK: 状态

    private var requestedLoad = false
    private var currentAvatarURL: URL?
    private var lastLayoutWidth: CGFloat = 0
    /// 返回首页时恢复滚动位置。
    private var savedOffset: CGPoint?
    private var needsOffsetRestore = false
    private var heroSignature = "\u{0}"
    private var shelfSignatures: [String] = []

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background
        buildTopBar()
        buildCollection()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        if savedOffset != nil {
            needsOffsetRestore = true
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        savedOffset = collectionView.contentOffset
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBottomInset()
        let width = view.bounds.width
        if abs(width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = width
            collectionView.setCollectionViewLayout(makeLayout(), animated: false)
        }
        if needsOffsetRestore, let offset = savedOffset, collectionView.contentSize.height > offset.y {
            collectionView.setContentOffset(offset, animated: false)
            needsOffsetRestore = false
        }
    }

    /// 底部给标签栏（含安全区）留位置：最后一个分区不能被玻璃标签栏压住。
    private func updateBottomInset() {
        let tabHeight = tabBarController?.tabBar.bounds.height ?? 0
        let safeBottom = view.safeAreaInsets.bottom
        let bottom = max(tabHeight + safeBottom, AppleUI.Metric.contentBottomInset)
        if abs(collectionView.contentInset.bottom - bottom) > 0.5 {
            collectionView.contentInset.bottom = bottom
        }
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
        searchContainer.backgroundColor = AppleUI.Role.surface2
        searchContainer.layer.cornerRadius = AppleUI.Radius.searchBar
        searchContainer.layer.cornerCurve = .continuous
        searchContainer.clipsToBounds = true
        searchContainer.isAccessibilityElement = true
        searchContainer.accessibilityLabel = "搜索"
        searchContainer.accessibilityTraits = .button
        searchContainer.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openSearch)))
        topBar.addSubview(searchContainer)

        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "搜索视频、番剧或up主"
        searchBar.searchTextField.backgroundColor = .clear
        searchBar.searchTextField.borderStyle = .none
        searchBar.searchTextField.textColor = AppleUI.Role.textPrimary
        searchBar.searchTextField.leftView?.tintColor = AppleUI.Role.textSecondary
        searchBar.isUserInteractionEnabled = false
        searchBar.backgroundImage = UIImage()
        searchContainer.addSubview(searchBar)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 52),

            avatarControl.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            avatarControl.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            avatarControl.widthAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
            avatarControl.heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),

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
            searchBar.topAnchor.constraint(equalTo: searchContainer.topAnchor),
            searchBar.bottomAnchor.constraint(equalTo: searchContainer.bottomAnchor),
        ])
    }

    private func buildCollection() {
        lastLayoutWidth = view.bounds.width
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = AppleUI.Role.background
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        // 横向手势留给内层（hero 轮播、横滑货架）：
        // 外层开始滚动时不取消已经落在内层 collection view 上的触摸，否则横滑货架滑不动。
        collectionView.isDirectionalLockEnabled = true
        collectionView.canCancelContentTouches = false
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: AppleUI.Metric.contentBottomInset, right: 0)
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(HeroCarouselCell.self, forCellWithReuseIdentifier: HeroCarouselCell.reuseID)
        collectionView.register(ShelfHeaderCell.self, forCellWithReuseIdentifier: ShelfHeaderCell.reuseID)
        collectionView.register(ShelfCollectionCell.self, forCellWithReuseIdentifier: ShelfCollectionCell.reuseID)
        view.addSubview(collectionView)

        refreshControl.tintColor = AppleUI.Role.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// 首页布局：section 0 = hero 轮播，section 1...3 = 标题行 + 横向货架。
    private func makeLayout() -> UICollectionViewCompositionalLayout {
        let heroHeight = view.bounds.width * 9.0 / 16.0 + 170
        let layout = UICollectionViewCompositionalLayout { [weak self] sectionIndex, _ in
            guard let self else { return nil }
            if sectionIndex == 0 {
                let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .absolute(heroHeight)
                ))
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1),
                        heightDimension: .absolute(heroHeight)
                    ),
                    subitems: [item]
                )
                return NSCollectionLayoutSection(group: group)
            }
            guard let section = MobileHomeSection.allCases[safe: sectionIndex - 1] else { return nil }
            let style = section.shelfStyle
            let header = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(AppleUI.Metric.hitArea)
            ))
            let body = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(style.cardHeight)
            ))
            let group = NSCollectionLayoutGroup.vertical(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .absolute(AppleUI.Metric.hitArea + AppleUI.Metric.sectionTitleGap + style.cardHeight)
                ),
                subitems: [header, body]
            )
            group.interItemSpacing = .fixed(AppleUI.Metric.sectionTitleGap)
            let layoutSection = NSCollectionLayoutSection(group: group)
            // 货架自己的 layout 已经有 20 的左右边距，这里不再重复加。
            layoutSection.contentInsets = NSDirectionalEdgeInsets(
                top: AppleUI.Metric.sectionGapV,
                leading: 0,
                bottom: 0,
                trailing: 0
            )
            return layoutSection
        }
        return layout
    }

    // MARK: 交互

    @objc private func openSearch() {
        guard let navigationController else { return }
        shell.root?.pushSearch(from: navigationController)
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.shelves.refresh(model: self.model)
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }

    /// 「查看全部 ›」：进入分区二级页。
    private func openSection(_ section: MobileHomeSection) {
        guard let navigationController else { return }
        let entries = entries(for: section)
        let list = MobileHomeSectionListViewController(section: section, entries: entries, shell: shell)
        navigationController.pushViewController(list, animated: true)
    }

    /// hero 的「更多」：进 UP 主空间。
    private func openUPSpace(_ entry: MobileHomeEntry) {
        guard let navigationController, let mid = entry.video.ownerMid else { return }
        let route = MobileUPRoute(
            mid: mid,
            name: entry.video.ownerName,
            avatarURL: entry.video.ownerFaceURL
        )
        navigationController.pushViewController(MobileUpSpaceViewController(route: route), animated: true)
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
            _ = self.shelves.hero
            _ = self.shelves.recommend
            _ = self.shelves.hot
            _ = self.shelves.follow
            _ = self.shelves.hotPending
            _ = self.shelves.hotFailed
            _ = self.shelves.followPending
            _ = self.shelves.followFailed
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        applyAvatar(url: model.activeAccount?.avatarURL)
        applyHero()
        applyShelves()

        // 核心就绪后拉一次分区。
        if model.coreState == .ready, !requestedLoad {
            requestedLoad = true
            Task { [weak self] in
                guard let self else { return }
                await self.shelves.loadAll(model: self.model)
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
            circle.backgroundColor = AppleUI.Role.surface2
            circle.layer.cornerRadius = 17
            circle.isUserInteractionEnabled = false
            let icon = UIImageView(image: UIImage(
                systemName: "person",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            ))
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.tintColor = AppleUI.Role.textTertiary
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

    /// hero 轮播内容：特别关注投稿，没有就回落一条普通推荐（绝不留空）。
    private func heroEntries() -> [MobileHomeEntry] {
        if !shelves.hero.isEmpty { return shelves.hero }
        let fallback = shelves.recommend.first ?? model.videos.first.map { MobileHomeEntry(video: $0) }
        return fallback.map { [$0] } ?? []
    }

    private func applyHero() {
        let entries = heroEntries()
        let signature = entries.map { "\($0.id)#\($0.video.title)" }.joined(separator: ",")
        guard signature != heroSignature else { return }
        heroSignature = signature
        collectionView.reloadSections(IndexSet(integer: 0))
    }

    private func entries(for section: MobileHomeSection) -> [MobileHomeEntry] {
        switch section {
        case .recommend: return shelves.recommend
        case .hot: return shelves.hot
        case .follow: return shelves.follow
        }
    }

    private func applyShelves() {
        var signatures: [String] = []
        for (index, section) in MobileHomeSection.allCases.enumerated() {
            let entries = entries(for: section)
            let loginPrompt = section == .follow && !model.hasAccount
            let signature = "\(section.rawValue)|\(loginPrompt)|\(entries.map(\.id).joined(separator: ","))"
            signatures.append(signature)
            if index < shelfSignatures.count, shelfSignatures[index] == signature { continue }
            collectionView.reloadSections(IndexSet(integer: index + 1))
        }
        shelfSignatures = signatures
    }
}

// MARK: - 数据源

extension MobileHomeViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        1 + MobileHomeSection.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        section == 0 ? 1 : 2
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        if indexPath.section == 0 {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: HeroCarouselCell.reuseID,
                for: indexPath
            ) as! HeroCarouselCell
            let entries = heroEntries()
            cell.carousel.configure(entries: entries)
            cell.carousel.onPlay = { [weak self] entry in
                self?.openVideo(entry.video)
            }
            cell.carousel.onMore = { [weak self] entry in
                self?.openUPSpace(entry)
            }
            return cell
        }

        guard let section = MobileHomeSection.allCases[safe: indexPath.section - 1] else {
            return collectionView.dequeueReusableCell(withReuseIdentifier: ShelfHeaderCell.reuseID, for: indexPath)
        }
        if indexPath.item == 0 {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ShelfHeaderCell.reuseID,
                for: indexPath
            ) as! ShelfHeaderCell
            cell.configure(title: section.title) { [weak self] in
                self?.openSection(section)
            }
            return cell
        }

        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ShelfCollectionCell.reuseID,
            for: indexPath
        ) as! ShelfCollectionCell
        let loginPrompt = section == .follow && !model.hasAccount
        cell.shelf.configure(
            entries: entries(for: section),
            style: section.shelfStyle,
            showsLoginPrompt: loginPrompt
        )
        cell.shelf.onSelect = { [weak self] entry in
            self?.openVideo(entry.video)
        }
        cell.shelf.onLogin = { [weak self] in
            self?.model.presentLogin()
        }
        return cell
    }
}

// MARK: - 小工具

extension Array {
    /// 安全下标。
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
