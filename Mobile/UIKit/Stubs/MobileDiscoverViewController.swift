import UIKit

/// 发现（规格 §5，UIKit 版）：顶栏搜索圆条 → 分类条「发现」→ 两个入口卡（排行榜 / 每周必看）
/// → 入口列表（专栏 / 话题 / 分区 / 直播 / 番剧 / 推送）。
final class MobileDiscoverViewController: UIViewController {

    private var model: AppModel { MobileUIShell.shared.model }

    private let topBar = UIView()
    private let tabStrip = UIView()
    private let scrollView = discoverScrollView()
    private let contentStack = UIStackView()
    private let listCard = UIView()
    private let listStack = UIStackView()
    private var searchBar: DiscoverSearchBarView!

    private var listSignature = "\u{0}"

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas
        buildTopBar()
        buildTabStrip()
        buildScroll()
        armModel()
        applyModel()
        Task { [weak self] in
            guard let self else { return }
            if self.model.hasAccount, !self.model.liveLoaded {
                await self.model.loadLiveFeed(reset: true)
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: 顶栏（高 46）

    private func buildTopBar() {
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        searchBar = DiscoverSearchBarView { [weak self] in
            self?.push(MobileSearchViewController())
        }
        topBar.addSubview(searchBar)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 46),

            searchBar.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 16),
            searchBar.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -16),
            searchBar.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            searchBar.heightAnchor.constraint(equalToConstant: 36),
        ])
    }

    // MARK: 分类条（高 40；单 tab「发现」+ 20×3 下划线距底 4）

    private func buildTabStrip() {
        tabStrip.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabStrip)

        let label = UILabel.bili("发现", .tab(true), color: BiliUI.pink)
        label.textAlignment = .center
        let underline = UIView()
        underline.translatesAutoresizingMaskIntoConstraints = false
        underline.backgroundColor = BiliUI.pink
        underline.layer.cornerRadius = 1.5
        underline.layer.cornerCurve = .continuous

        tabStrip.addSubview(label)
        tabStrip.addSubview(underline)

        NSLayoutConstraint.activate([
            tabStrip.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            tabStrip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabStrip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabStrip.heightAnchor.constraint(equalToConstant: 40),

            underline.bottomAnchor.constraint(equalTo: tabStrip.bottomAnchor, constant: -4),
            underline.centerXAnchor.constraint(equalTo: tabStrip.centerXAnchor),
            underline.widthAnchor.constraint(equalToConstant: 20),
            underline.heightAnchor.constraint(equalToConstant: 3),

            label.centerXAnchor.constraint(equalTo: tabStrip.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: underline.topAnchor, constant: -4),
        ])
    }

    // MARK: 滚动内容

    private func buildScroll() {
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: tabStrip.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        discoverPinScrollContent(
            contentStack,
            in: scrollView,
            horizontalInset: 16,
            topInset: 0,
            bottomInset: AppleUI.Metric.contentBottomInset
        )

        // 入口卡（2 列、间距 8、高 92）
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
            grid.topAnchor.constraint(equalTo: gridHost.topAnchor, constant: 4),
            grid.leadingAnchor.constraint(equalTo: gridHost.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: gridHost.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: gridHost.bottomAnchor),
        ])
        contentStack.addArrangedSubview(gridHost)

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
        contentStack.addArrangedSubview(listCard)
        contentStack.setCustomSpacing(12, after: gridHost)
    }

    private func rebuildList() {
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

        for (index, row) in rows.enumerated() {
            let view = DiscoverEntryRowView(
                title: row.title,
                subtitle: row.subtitle,
                systemImage: row.icon,
                tint: row.tint,
                onTap: row.action
            )
            listStack.addArrangedSubview(view)
            listStack.addArrangedSubview(discoverHairline(leading: 48))
            _ = index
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

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.hasAccount
            _ = self.model.liveFollowedLiveCount
            _ = self.model.liveLoaded
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let subtitle = liveSubtitle
        guard subtitle != listSignature else { return }
        listSignature = subtitle
        rebuildList()
    }

    // MARK: 导航

    private func push(_ viewController: UIViewController) {
        navigationController?.pushViewController(viewController, animated: true)
    }
}
