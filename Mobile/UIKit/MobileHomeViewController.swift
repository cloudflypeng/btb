import UIKit

/// 首页（UIKit 版）：顶栏（头像 + 搜索）→ hero 轮播 → 三个分区（推荐视频 / 热门视频 / 订阅更新）。
///
/// 整页是**一个** `UICollectionView` + compositional layout，所有横向内容都是正交滚动 section：
/// - hero：`.groupPaging` 正交 section（一屏一张，手指可拖动切页，无箭头）+ 独立分页点 section
/// - 每个分区：独立标题 section + `.continuous` 正交货架 section
///
/// 不再把横向 collection view 嵌进外层 cell（那样外层会抢走 pan 手势，货架滑不动）。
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

    // MARK: 布局分区

    private enum SectionPart {
        case hero
        case heroDots
        case header(MobileHomeSection)
        case shelf(MobileHomeSection)
    }

    private var sectionParts: [SectionPart] {
        var parts: [SectionPart] = [.hero, .heroDots]
        for section in MobileHomeSection.allCases {
            parts.append(.header(section))
            parts.append(.shelf(section))
        }
        return parts
    }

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
    /// 返回首页时恢复滚动位置 + hero 页码。
    private var savedOffset: CGPoint?
    private var savedHeroPage = 0
    private var needsOffsetRestore = false
    private var needsHeroPageRestore = false
    private var heroPage = 0
    /// 观察 hero 正交滚动视图的横向位置，驱动 6pt 分页点。
    private var heroScrollObservation: NSKeyValueObservation?
    private var observedHeroScrollView: UIScrollView?

    private var heroSignature = "\u{0}"
    /// 上一轮渲染时 hero 的条数，用来判断能不能只重载分区。
    private var heroItemCount = 0
    /// 当前 hero 标题占一行还是两行（规格 §15 的高度预算）。
    private var heroTitleHeight: CGFloat = 27
    /// hero 第一张的 id：第一张变了才把页码归零，否则保留当前页。
    private var heroFirstID: String?
    /// 各货架上一轮的条数。
    private var shelfCounts: [Int] = []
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
            needsHeroPageRestore = true
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        savedOffset = collectionView.contentOffset
        savedHeroPage = heroPage
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBottomInset()
        let width = view.bounds.width
        if abs(width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = width
            collectionView.setCollectionViewLayout(makeLayout(), animated: false)
        }
        bindHeroPagination()
        if needsOffsetRestore, let offset = savedOffset, collectionView.contentSize.height > offset.y {
            collectionView.setContentOffset(offset, animated: false)
            needsOffsetRestore = false
        }
        restoreHeroPageIfNeeded()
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
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: AppleUI.Metric.contentBottomInset, right: 0)
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(HeroSlideCell.self, forCellWithReuseIdentifier: HeroSlideCell.reuseID)
        collectionView.register(HeroDotsCell.self, forCellWithReuseIdentifier: HeroDotsCell.reuseID)
        collectionView.register(ShelfHeaderCell.self, forCellWithReuseIdentifier: ShelfHeaderCell.reuseID)
        collectionView.register(ShelfVideoCardCell.self, forCellWithReuseIdentifier: ShelfVideoCardCell.reuseID)
        collectionView.register(ShelfLoginPromptCell.self, forCellWithReuseIdentifier: ShelfLoginPromptCell.reuseID)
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

    /// 首页布局：hero（`.groupPaging`）+ 分页点 + 每分区标题与 `.continuous` 货架。
    private func makeLayout() -> UICollectionViewCompositionalLayout {
        let heroHeight = HeroSlideView.totalHeight(forWidth: view.bounds.width, titleHeight: heroTitleHeight)
        return UICollectionViewCompositionalLayout { [weak self] sectionIndex, _ in
            guard let self, let part = self.sectionParts[safe: sectionIndex] else { return nil }
            switch part {
            case .hero:
                let section = ShelfLayout.heroSection(height: heroHeight)
                // 正交分页的当前页以布局给的横向偏移为准：分页点跟着当前页走。
                section.visibleItemsInvalidationHandler = { [weak self] _, offset, env in
                    guard let self else { return }
                    self.syncHeroPage(offsetX: offset.x, pageWidth: env.container.contentSize.width)
                }
                return section

            case .heroDots:
                let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .absolute(18)
                ))
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1),
                        heightDimension: .absolute(18)
                    ),
                    subitems: [item]
                )
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 0, bottom: 14, trailing: 0)
                return section

            case .header:
                let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .absolute(AppleUI.Metric.hitArea)
                ))
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1),
                        heightDimension: .absolute(AppleUI.Metric.hitArea)
                    ),
                    subitems: [item]
                )
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(
                    top: sectionIndex == 2 ? 0 : AppleUI.Metric.sectionGapV,
                    leading: 0,
                    bottom: AppleUI.Metric.sectionTitleGap,
                    trailing: 0
                )
                return section

            case .shelf(let homeSection):
                var section = ShelfLayout.horizontalSection(itemHeight: homeSection.shelfStyle.cardHeight)
                section.contentInsets.top = 0
                section.contentInsets.bottom = 0
                return section
            }
        }
    }

    // MARK: Hero 分页点

    /// compositional layout 为 hero 正交 section 创建的横向滚动视图。
    private var heroOrthogonalScrollView: UIScrollView? {
        let heroHeight = HeroSlideView.totalHeight(forWidth: collectionView.bounds.width, titleHeight: heroTitleHeight)
        let candidates = collectionView.subviews.compactMap { $0 as? UIScrollView }.filter { scroll in
            scroll !== collectionView
                && abs(scroll.bounds.width - collectionView.bounds.width) < 2
                && abs(scroll.bounds.height - heroHeight) < 2
        }
        // 重排布局后可能残留旧的横向滚动视图；取内容最宽的那个才是真正在分页的视图，
        // 否则 KVO 会挂在旧视图上，分页点不跟着换页更新。
        return candidates.max { $0.contentSize.width < $1.contentSize.width }
    }

    private func bindHeroPagination() {
        let scroll = heroOrthogonalScrollView
        guard scroll !== observedHeroScrollView else { return }
        heroScrollObservation?.invalidate()
        heroScrollObservation = nil
        observedHeroScrollView = scroll
        guard let scroll else { return }
        heroScrollObservation = scroll.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scrollView, _ in
            guard let self else { return }
            // 只在滚动停稳后算页码：跟手滚到一半不提前亮，停稳后一次跳到新页。
            guard !scrollView.isDragging, !scrollView.isDecelerating else { return }
            let width = scrollView.bounds.width
            let count = self.heroEntries().count
            guard width > 0, count > 0 else { return }
            let page = Int((scrollView.contentOffset.x / width).rounded())
            self.setHeroPage(max(0, min(page, count - 1)))
        }
    }

    /// 停稳后按 offset / 页宽四舍五入算当前页（集合视图会把内层横向滚动的
    /// 回调转发给 delegate，比 KVO 更可靠）。
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        syncHeroPage(from: scrollView)
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        syncHeroPage(from: scrollView)
    }

    private func syncHeroPage(offsetX: CGFloat, pageWidth: CGFloat) {
        guard pageWidth > 0 else { return }
        let count = heroEntries().count
        guard count > 0 else { return }
        let page = max(0, min(Int((offsetX / pageWidth).rounded()), count - 1))
        guard page != heroPage else { return }
        setHeroPage(page)
    }

    private func syncHeroPage(from scrollView: UIScrollView) {
        guard scrollView !== collectionView else { return }
        let heroHeight = HeroSlideView.totalHeight(forWidth: collectionView.bounds.width, titleHeight: heroTitleHeight)
        guard abs(scrollView.bounds.width - collectionView.bounds.width) < 2,
              abs(scrollView.bounds.height - heroHeight) < 2 else { return }
        let width = scrollView.bounds.width
        let count = heroEntries().count
        guard width > 0, count > 0 else { return }
        let page = Int((scrollView.contentOffset.x / width).rounded())
        setHeroPage(max(0, min(page, count - 1)))
    }

    private func setHeroPage(_ page: Int) {
        heroPage = page
        updateHeroDots()
    }

    private func updateHeroDots() {
        let entries = heroEntries()
        guard !entries.isEmpty else { return }
        let cell = collectionView.cellForItem(at: IndexPath(item: 0, section: 1)) as? HeroDotsCell
        cell?.dots.configure(count: entries.count, currentPage: max(0, min(heroPage, entries.count - 1)))
    }

    private func restoreHeroPageIfNeeded() {
        guard needsHeroPageRestore else { return }
        guard let scroll = heroOrthogonalScrollView, scroll.bounds.width > 0 else { return }
        let count = heroEntries().count
        guard savedHeroPage < count else {
            needsHeroPageRestore = false
            return
        }
        let maxX = max(0, scroll.contentSize.width - scroll.bounds.width)
        let x = min(CGFloat(savedHeroPage) * scroll.bounds.width, maxX)
        if savedHeroPage > 0, x <= 0 { return }
        scroll.setContentOffset(CGPoint(x: x, y: 0), animated: false)
        setHeroPage(savedHeroPage)
        needsHeroPageRestore = false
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
        // model.videos 是 core 启动后异步填进来的，晚到时要让推荐货架跟着刷新；
        // 只在 loadAll 里取一次快照会和它赛跑，推荐永远是空的。
        shelves.applyRecommend(model: model)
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
    /// hero 长按系统菜单：稍后再看走真实接口，不感兴趣从 hero 里移除并刷新，举报给出提交反馈。
    private func handleHeroMenu(_ action: HeroMenuAction, entry: MobileHomeEntry) {
        switch action {
        case .watchLater:
            Task { [weak self] in await self?.model.addToWatchLater(entry.video) }
        case .notInterested:
            shelves.hero.removeAll { $0.id == entry.id }
            model.showToast("已减少此类内容推荐")
            applyHero()
        case .report:
            model.showToast("举报已提交")
        }
    }

    private func heroEntries() -> [MobileHomeEntry] {
        // 同一个视频只出现一次：正交 section 的 item id 重复会让集合视图直接崩。
        var seen = Set<String>()
        var unique: [MobileHomeEntry] = []
        for entry in shelves.hero where !seen.contains(entry.id) {
            seen.insert(entry.id)
            unique.append(entry)
        }
        if !unique.isEmpty { return unique }
        let fallback = shelves.recommend.first ?? model.videos.first.map { MobileHomeEntry(video: $0) }
        return fallback.map { [$0] } ?? []
    }

    private func applyHero() {
        let entries = heroEntries()
        let signature = entries.map { "\($0.id)#\($0.video.title)" }.joined(separator: ",")
        guard signature != heroSignature else { return }
        heroSignature = signature
        // 当前页是独立状态：hero 会分两次刷新（特别关注 → 推荐补足），
        // 第二次刷新时只要第一张没变就保留用户已经翻到的页，不归零。
        let firstID = entries.first?.id
        if heroFirstID != firstID {
            heroFirstID = firstID
            heroPage = 0
        } else {
            heroPage = max(0, min(heroPage, entries.count - 1))
        }
        let measured = entries.map { HeroSlideView.titleHeight(for: $0.video.title, width: view.bounds.width) }.max() ?? 27
        if measured != heroTitleHeight {
            heroTitleHeight = measured
            collectionView.collectionViewLayout.invalidateLayout()
        }
        // 条数变了就整表重载：只 reloadSections 会让集合视图按旧快照里的
        // 条数校验，直接抛 "Invalid Number Of Items In Section"。
        if heroItemCount != entries.count {
            heroItemCount = entries.count
            collectionView.reloadData()
        } else {
            collectionView.reloadSections(IndexSet(integer: 0))
            collectionView.reloadSections(IndexSet(integer: 1))
        }
        if !needsHeroPageRestore, heroPage == 0 {
            heroOrthogonalScrollView?.setContentOffset(.zero, animated: false)
        }
        bindHeroPagination()
        updateHeroDots()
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
            let range = IndexSet(integersIn: (2 + index * 2)...(3 + index * 2))
            let count = entries.count + (loginPrompt ? 1 : 0)
            if index >= shelfCounts.count || shelfCounts[index] != count {
                // 条数变了整表重载，避免集合视图按旧条数校验崩溃。
                shelfCounts = []
                collectionView.reloadData()
                shelfSignatures = signatures
                return
            }
            collectionView.reloadSections(range)
        }
        shelfSignatures = signatures
        shelfCounts = MobileHomeSection.allCases.enumerated().map { index, section in
            let entries = entries(for: section)
            let loginPrompt = section == .follow && !model.hasAccount
            return entries.count + (loginPrompt ? 1 : 0)
        }
    }
}

// MARK: - 数据源

extension MobileHomeViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        sectionParts.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        guard let part = sectionParts[safe: section] else { return 0 }
        switch part {
        case .hero:
            return heroEntries().count
        case .heroDots, .header:
            return 1
        case .shelf(let homeSection):
            return homeSection == .follow && !model.hasAccount ? 1 : entries(for: homeSection).count
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let part = sectionParts[safe: indexPath.section] else {
            return UICollectionViewCell(frame: .zero)
        }
        switch part {
        case .hero:
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: HeroSlideCell.reuseID,
                for: indexPath
            ) as! HeroSlideCell
            let entry = heroEntries()[indexPath.item]
            cell.configure(
                entry: entry,
                onPlay: { [weak self] in self?.openVideo(entry.video) },
                onMore: { [weak self] in self?.openUPSpace(entry) },
                onMenu: { [weak self] action in self?.handleHeroMenu(action, entry: entry) }
            )
            return cell

        case .heroDots:
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: HeroDotsCell.reuseID,
                for: indexPath
            ) as! HeroDotsCell
            let entries = heroEntries()
            cell.dots.configure(count: entries.count, currentPage: max(0, min(heroPage, entries.count - 1)))
            return cell

        case .header(let homeSection):
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ShelfHeaderCell.reuseID,
                for: indexPath
            ) as! ShelfHeaderCell
            cell.configure(title: homeSection.title) { [weak self] in
                self?.openSection(homeSection)
            }
            return cell

        case .shelf(let homeSection):
            if homeSection == .follow && !model.hasAccount {
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: ShelfLoginPromptCell.reuseID,
                    for: indexPath
                ) as! ShelfLoginPromptCell
                cell.configure(onLogin: { [weak self] in self?.model.presentLogin() })
                return cell
            }
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ShelfVideoCardCell.reuseID,
                for: indexPath
            ) as! ShelfVideoCardCell
            let entry = entries(for: homeSection)[indexPath.item]
            cell.configure(entry: entry, style: homeSection.shelfStyle)
            return cell
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard case .shelf(let homeSection)? = sectionParts[safe: indexPath.section],
              !(homeSection == .follow && !model.hasAccount) else { return }
        let entry = entries(for: homeSection)[indexPath.item]
        openVideo(entry.video)
    }
}

// MARK: - 小工具

extension Array {
    /// 安全下标。
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
