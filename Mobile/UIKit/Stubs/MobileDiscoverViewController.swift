import UIKit

/// 发现 tab 的首屏（批次四规格 §2）：热门榜。
///
/// 版面：系统导航栏大标题「热门」→ 一行分类 chip（全部 / 动画 / 音乐 / 游戏 / 知识 / 生活）
/// → 单列视频卡（封面 168 宽 16:9 圆角 12 + 右侧标题 / UP 名 · 播放量，前三名封面左上角序号徽章）
/// → 滚到底自动加载。原有的发现入口（搜索 / 排行榜 / 每周必看 / 专栏 / 话题 / 分区 / 直播 /
/// 番剧 / 推送）保留在榜单后面的「更多发现」里。
final class MobileDiscoverViewController: UIViewController {

    /// 分类 chip（rid 走榜单接口）。
    private enum HotCategory: Int, CaseIterable {
        case all
        case anime
        case music
        case game
        case knowledge
        case life

        var title: String {
            switch self {
            case .all: return "全部"
            case .anime: return "动画"
            case .music: return "音乐"
            case .game: return "游戏"
            case .knowledge: return "知识"
            case .life: return "生活"
            }
        }

        var rid: Int {
            switch self {
            case .all: return 0
            case .anime: return 1
            case .music: return 3
            case .game: return 4
            case .knowledge: return 36
            case .life: return 160
            }
        }
    }

    private var model: AppModel { MobileUIShell.shared.model }

    private let chipsView = HotCategoryChipsView(titles: HotCategory.allCases.map(\.title))
    private let scrollView = discoverScrollView()
    private let contentStack = UIStackView()
    private let footer = InfiniteFooterView(
        loadingText: "正在加载…",
        retryText: "加载失败，请重试",
        spinnerSize: 16
    )

    private var category: HotCategory = .all
    private var videos: [VideoItem] = []
    private var visibleCount = 10
    private var isLoading = false
    private var failed = false
    private var loadTask: Task<Void, Never>?
    private var loadID = UUID()
    private var signature = "\u{0}"
    private var didLoadOnce = false

    /// 「更多发现」里的入口列表（跟原来发现页一致）。
    private let listCard = UIView()
    private let listStack = UIStackView()
    private var listSignature = "\u{0}"

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background

        navigationItem.title = "热门"
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.backButtonDisplayMode = .minimal

        buildLayout()
        wire()
        armModel()
        applyModel()
        // 核心已经 ready 之后才创建这个页面时，coreState 不会再变，
        // 所以这里主动拉一次；didLoadOnce 保证不会重复拉。
        startLoadIfNeeded()
        Task { [weak self] in
            guard let self else { return }
            if self.model.hasAccount, !self.model.liveLoaded {
                await self.model.loadLiveFeed(reset: true)
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        startLoadIfNeeded()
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

    // MARK: 构建

    private func buildLayout() {
        chipsView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chipsView)

        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        discoverPinScrollContent(
            contentStack,
            in: scrollView,
            horizontalInset: AppleUI.Metric.pageMargin,
            topInset: AppleUI.Metric.Grid.md,
            bottomInset: AppleUI.Metric.contentBottomInset
        )

        NSLayoutConstraint.activate([
            chipsView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            chipsView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chipsView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: chipsView.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func wire() {
        chipsView.onSelect = { [weak self] index in
            guard let self else { return }
            let next = HotCategory(rawValue: index) ?? .all
            guard next != self.category else { return }
            self.category = next
            self.videos = []
            self.visibleCount = 10
            self.failed = false
            self.applyModel()
            self.startLoad()
        }

        footer.onLoadMore = { [weak self] in
            self?.loadMore()
        }
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.hasAccount
            _ = self.model.liveLoaded
            _ = self.model.liveFollowedLiveCount
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
            self?.startLoadIfNeeded()
        })
    }

    private func applyModel() {
        let key = [
            "\(category.rawValue)",
            "\(videos.count)",
            "\(visibleCount)",
            failed ? "err" : "ok",
            isLoading ? "loading" : "idle",
        ].joined(separator: "|")
        guard key != signature else { return }
        signature = key
        rebuildContent()

        footer.update(
            isLoading: isLoading,
            hasMore: visibleCount < videos.count,
            failed: failed,
            endText: "没有更多了"
        )

        // 「更多发现」里的入口副标题会随登录 / 直播状态变。
        let subtitle = liveSubtitle
        if subtitle != listSignature {
            listSignature = subtitle
            rebuildEntries()
        }
    }

    private func rebuildContent() {
        contentStack.arrangedSubviews.forEach {
            contentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        if videos.isEmpty {
            if failed {
                let state = FailureStateView(onRetry: { [weak self] in self?.retry() })
                state.heightAnchor.constraint(equalToConstant: 220).isActive = true
                contentStack.addArrangedSubview(state)
            } else if isLoading {
                let loading = UILabel(
                    text: "正在加载…",
                    font: AppleUI.Semantic.meta,
                    color: AppleUI.Role.textTertiary,
                    alignment: .center
                )
                loading.heightAnchor.constraint(equalToConstant: 120).isActive = true
                contentStack.addArrangedSubview(loading)
            } else {
                let state = LandingStateView(
                    icon: "chart.bar.xaxis",
                    title: MobileHotTabCopy.emptyTitle,
                    subtitle: MobileHotTabCopy.emptyAction
                )
                state.heightAnchor.constraint(equalToConstant: 220).isActive = true
                contentStack.addArrangedSubview(state)
            }
            // 榜单没内容时，下面的发现入口也要能进。
            contentStack.setCustomSpacing(AppleUI.Metric.sectionGap, after: contentStack.arrangedSubviews.last!)
            contentStack.addArrangedSubview(makeMoreDiscoverSection())
            return
        }

        for (index, video) in videos.prefix(visibleCount).enumerated() {
            let entry = MobileHomeEntry(video: video, rank: index + 1)
            let row = VideoListRowView()
            row.configure(entry: entry, showsViewCount: true, rank: index + 1)
            row.isUserInteractionEnabled = false
            let host = UIControl()
            host.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(row)
            NSLayoutConstraint.activate([
                row.topAnchor.constraint(equalTo: host.topAnchor),
                row.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                row.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                row.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            ])
            host.addAction(UIAction { [weak self] _ in self?.openVideo(video) }, for: .touchUpInside)
            contentStack.addArrangedSubview(host)
            contentStack.setCustomSpacing(AppleUI.Metric.cardSpacing, after: host)
        }

        contentStack.addArrangedSubview(footer)
        contentStack.setCustomSpacing(AppleUI.Metric.sectionGap, after: footer)
        contentStack.addArrangedSubview(makeMoreDiscoverSection())
    }

    // MARK: 更多发现（保留原来的发现入口）

    private func makeMoreDiscoverSection() -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .fill
        container.spacing = 0

        let title = UILabel(
            text: "更多发现",
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary
        )
        let titleWrap = UIView()
        titleWrap.translatesAutoresizingMaskIntoConstraints = false
        titleWrap.addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: titleWrap.leadingAnchor),
            title.trailingAnchor.constraint(equalTo: titleWrap.trailingAnchor),
            title.topAnchor.constraint(equalTo: titleWrap.topAnchor, constant: 12),
            title.bottomAnchor.constraint(equalTo: titleWrap.bottomAnchor, constant: -12),
        ])
        container.addArrangedSubview(titleWrap)

        // 搜索入口
        let search = DiscoverEntryRowView(
            title: "搜索",
            subtitle: "搜索视频、番剧或 up 主",
            systemImage: "magnifyingglass",
            tint: BiliUI.pink
        ) { [weak self] in
            self?.push(MobileSearchViewController())
        }
        container.addArrangedSubview(search)
        container.setCustomSpacing(AppleUI.Metric.Grid.md, after: search)

        // 两个入口卡（排行榜 / 每周必看）
        let gridHost = UIView()
        gridHost.translatesAutoresizingMaskIntoConstraints = false
        let grid = UIStackView()
        grid.axis = .horizontal
        grid.alignment = .fill
        grid.spacing = 8
        grid.distribution = .fillEqually
        grid.translatesAutoresizingMaskIntoConstraints = false

        let ranking = DiscoverEntryCardView(
            title: "排行榜",
            subtitle: "全站热门视频",
            systemImage: "chart.bar.fill",
            tint: BiliUI.pink,
            background: BiliUI.pinkSoft
        ) { [weak self] in
            self?.push(MobileRankingViewController())
        }
        let weekly = DiscoverEntryCardView(
            title: "每周必看",
            subtitle: "每周精选合集",
            systemImage: "calendar",
            tint: BiliUI.blue,
            background: BiliUI.blueSoft
        ) { [weak self] in
            self?.push(MobileWeeklyViewController())
        }
        grid.addArrangedSubview(ranking)
        grid.addArrangedSubview(weekly)
        gridHost.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: gridHost.topAnchor),
            grid.leadingAnchor.constraint(equalTo: gridHost.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: gridHost.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: gridHost.bottomAnchor),
        ])
        container.addArrangedSubview(gridHost)
        container.setCustomSpacing(AppleUI.Metric.Grid.md, after: gridHost)

        // 入口列表（canvasAlt 圆角 8 卡片）
        listCard.translatesAutoresizingMaskIntoConstraints = false
        listCard.backgroundColor = BiliUI.canvasAlt
        listCard.layer.cornerRadius = 8
        listCard.layer.cornerCurve = .continuous
        listCard.clipsToBounds = true

        listStack.axis = .vertical
        listStack.alignment = .fill
        listStack.spacing = 0
        listStack.translatesAutoresizingMaskIntoConstraints = false
        listCard.addSubview(listStack)
        NSLayoutConstraint.activate([
            listStack.topAnchor.constraint(equalTo: listCard.topAnchor),
            listStack.leadingAnchor.constraint(equalTo: listCard.leadingAnchor),
            listStack.trailingAnchor.constraint(equalTo: listCard.trailingAnchor),
            listStack.bottomAnchor.constraint(equalTo: listCard.bottomAnchor),
        ])
        container.addArrangedSubview(listCard)
        rebuildEntries()
        return container
    }

    private func rebuildEntries() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let rows: [(title: String, subtitle: String, icon: String, tint: UIColor, action: () -> Void)] = [
            ("专栏", "排行榜与深度阅读", "doc.text", BiliUI.blue, { [weak self] in
                self?.push(MobileArticleRankViewController())
            }),
            ("话题", "热门话题与讨论", "number", BiliUI.pink, { [weak self] in
                self?.push(MobileTopicSquareViewController())
            }),
            ("分区", "按动画、游戏、知识等分区浏览", "square.grid.2x2", BiliUI.blue, { [weak self] in
                self?.push(MobilePartitionsViewController())
            }),
            ("直播", liveSubtitle, "video", BiliUI.pink, { [weak self] in
                self?.push(MobileLiveListViewController())
            }),
            ("番剧", "新番时间表 · 排行榜 · 追番", "play.tv", BiliUI.blue, { [weak self] in
                self?.push(MobileAnimeViewController())
            }),
            ("推送", "内容更新与系统提醒", "bell", BiliUI.pink, { [weak self] in
                self?.push(MobilePushLandingViewController())
            }),
        ]

        for row in rows {
            let view = DiscoverEntryRowView(
                title: row.title,
                subtitle: row.subtitle,
                systemImage: row.icon,
                tint: row.tint,
                onTap: row.action
            )
            listStack.addArrangedSubview(view)
            listStack.addArrangedSubview(discoverHairline(leading: 48))
        }
    }

    private var liveSubtitle: String {
        if !model.hasAccount {
            return "登录后查看关注主播的直播间"
        }
        if model.liveFollowedLiveCount > 0 {
            return "\(model.liveFollowedLiveCount) 个关注正在直播"
        }
        if model.liveLoaded {
            return "关注的直播间与实时弹幕"
        }
        return "正在获取关注主播…"
    }

    // MARK: 加载

    /// 核心就绪后再拉榜单。
    private func startLoadIfNeeded() {
        guard !didLoadOnce, model.coreState == .ready else { return }
        didLoadOnce = true
        startLoad()
    }

    private func startLoad() {
        loadTask?.cancel()
        let id = UUID()
        loadID = id
        loadTask = Task { [weak self] in await self?.load(id: id) }
    }

    private func retry() {
        failed = false
        applyModel()
        startLoad()
    }

    private func load(id: UUID) async {
        isLoading = true
        failed = false
        applyModel()
        defer {
            if loadID == id {
                isLoading = false
                applyModel()
            }
        }
        do {
            let items = try await LandingAPI.rankingVideos(core: model.core, rid: category.rid)
            guard loadID == id else { return }
            videos = items
            visibleCount = min(10, items.count)
            applyModel()
        } catch {
            guard loadID == id else { return }
            videos = []
            failed = true
            applyModel()
        }
    }

    /// 滚到底：多露出 10 条。
    private func loadMore() {
        guard visibleCount < videos.count else { return }
        isLoading = true
        applyModel()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard let self else { return }
            self.visibleCount = min(self.videos.count, self.visibleCount + 10)
            self.isLoading = false
            self.applyModel()
        }
    }

    // MARK: 交互

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        MobileUIShell.shared.presentPlayer(video)
    }

    private func push(_ viewController: UIViewController) {
        navigationController?.pushViewController(viewController, animated: true)
    }
}

extension MobileDiscoverViewController: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let distance = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if distance < 240 {
            footer.triggerIfNeeded()
        }
    }
}
