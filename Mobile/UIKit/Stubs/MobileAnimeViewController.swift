import UIKit

/// 番剧索引（UIKit 版，对应 `MobileAnimeView`）：
/// 系统导航栏（空标题、inline、系统返回）+ 页头「番剧 + 刷新」+ 时间表 / 排行榜胶囊 +
/// 日期选择条 / 时间表卡片 / 排行行；刷新走下拉或刷新钮，点条目推入番剧详情页。
final class MobileAnimeViewController: UIViewController {

    private let model = MobileUIShell.shared.model

    private let headerView = UIView()
    private let titleLabel = UILabel(text: "番剧", font: AppleUI.font(size: 20, weight: .bold), color: AppThemeUI.text)
    private lazy var refreshButton = RefreshCircleButton { [weak self] in
        Task { [weak self] in
            await self?.model.loadAnimeFeed(reset: true)
        }
    }

    private let pillRow = UIView()
    private var pills: [AnimeTab: BiliPillControl] = [:]

    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentHost = UIView()

    private var bodySignature = "\u{0}"
    private var lastCoreState: CoreState?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never

        buildHeader()
        buildScroll()
        armObservation()
        apply()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: - 构建

    private func buildHeader() {
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)

        titleLabel.isUserInteractionEnabled = false
        headerView.addSubview(titleLabel)
        headerView.addSubview(refreshButton)

        pillRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pillRow)

        let pillStack = UIStackView()
        pillStack.axis = .horizontal
        pillStack.alignment = .center
        pillStack.spacing = 8
        pillStack.translatesAutoresizingMaskIntoConstraints = false
        for tab in AnimeTab.allCases {
            let pill = BiliPillControl(title: tab.title, isSelected: model.animeTab == tab) { [weak self] in
                guard let self else { return }
                Task { await self.model.setAnimeTab(tab) }
            }
            pills[tab] = pill
            pillStack.addArrangedSubview(pill)
        }
        let spacer = UIView()
        pillStack.addArrangedSubview(spacer)
        pillRow.addSubview(pillStack)

        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = AppThemeUI.divider
        view.addSubview(divider)
        dividerView = divider

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: 54),

            titleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: refreshButton.centerYAnchor),

            refreshButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -10),
            refreshButton.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 2),

            pillRow.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            pillRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pillRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pillRow.heightAnchor.constraint(equalToConstant: 40),

            pillStack.leadingAnchor.constraint(equalTo: pillRow.leadingAnchor, constant: 14),
            pillStack.trailingAnchor.constraint(equalTo: pillRow.trailingAnchor, constant: -14),
            pillStack.topAnchor.constraint(equalTo: pillRow.topAnchor),
            pillStack.bottomAnchor.constraint(equalTo: pillRow.bottomAnchor, constant: -8),

            divider.topAnchor.constraint(equalTo: pillRow.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 0.5),
        ])
    }

    private weak var dividerView: UIView?

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        refreshControl.tintColor = AppThemeUI.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentHost)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: dividerView!.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentHost.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentHost.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentHost.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    // MARK: - 观察

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.animeTab
            _ = self.model.animeTimeline
            _ = self.model.animeSelectedDay
            _ = self.model.animeRankItems
            _ = self.model.isLoadingAnime
            _ = self.model.animeLoaded
            _ = self.model.animeError
        }, onChange: { [weak self] in
            self?.armObservation()
            self?.apply()
        })
    }

    private func apply() {
        let core = model.coreState
        if core == .ready, lastCoreState != .ready, !model.animeLoaded, !model.isLoadingAnime {
            Task { await model.loadAnimeFeed(reset: true) }
        }
        lastCoreState = core

        if model.isLoadingAnime {
            refreshButton.isEnabled = false
        } else {
            refreshButton.unlock()
        }

        for (tab, pill) in pills {
            pill.setPillSelected(tab == model.animeTab)
        }

        let timelineKey = model.animeTimeline.map { day in
            let eps = day.episodes.map {
                "\($0.seasonID):\($0.title):\($0.pubIndex ?? ""):\($0.pubTime ?? ""):\($0.published ?? -1):\($0.coverURL?.absoluteString ?? "")"
            }.joined(separator: ",")
            return "\(day.date):\(day.isTodayDay):\(day.weekdayTitle):\(eps)"
        }.joined(separator: "|")
        let rankKey = model.animeRankItems.map {
            "\($0.seasonID):\($0.title):\($0.rank ?? 0):\($0.rating ?? ""):\($0.iconText ?? ""):\($0.newEp?.indexShow ?? $0.newEp?.desc ?? ""):\($0.coverURL?.absoluteString ?? "")"
        }.joined(separator: "|")
        let signature = "\(model.animeTab.rawValue)|\(model.isLoadingAnime)|\(model.animeError ?? "")|\(model.animeSelectedDay ?? "")|\(timelineKey)|\(rankKey)"
        guard signature != bodySignature else { return }
        bodySignature = signature
        rebuild()
    }

    private func rebuild() {
        let outer = UIStackView()
        outer.axis = .vertical
        outer.alignment = .fill
        outer.spacing = 0
        outer.translatesAutoresizingMaskIntoConstraints = false

        if model.isLoadingAnime && model.animeTimeline.isEmpty && model.animeRankItems.isEmpty {
            outer.addArrangedSubview(makeSpinnerHost())
        } else if let error = model.animeError,
                  model.animeTimeline.isEmpty && model.animeRankItems.isEmpty {
            let banner = ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadAnimeFeed(reset: true) }
            }
            outer.addArrangedSubview(AnimeInsetView(content: banner, insets: UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)))
        } else {
            switch model.animeTab {
            case .timeline:
                outer.addArrangedSubview(makeTimelineContent())
            case .rank:
                outer.addArrangedSubview(makeRankContent())
            }
        }

        contentHost.subviews.forEach { $0.removeFromSuperview() }
        contentHost.addFilling(outer)
    }

    private func makeSpinnerHost() -> UIView {
        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = AppThemeUI.brand
        spinner.startAnimating()
        host.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: host.topAnchor, constant: 80),
            spinner.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
        return host
    }

    private func makeTimelineContent() -> UIView {
        let root = UIStackView()
        root.axis = .vertical
        root.alignment = .fill
        root.spacing = 0
        root.translatesAutoresizingMaskIntoConstraints = false

        if model.animeTimeline.isEmpty {
            root.addArrangedSubview(AnimeEmptyHintView(icon: "calendar", title: "暂无更新时间表", message: "稍后刷新试试"))
            return root
        }

        let picker = makeDayPicker()
        root.addArrangedSubview(AnimeInsetView(content: picker, insets: UIEdgeInsets(top: 2, left: 0, bottom: 0, right: 0)))

        if let day = model.animeActiveDay, !day.episodes.isEmpty {
            let cards = UIStackView()
            cards.axis = .vertical
            cards.alignment = .fill
            cards.spacing = 8
            cards.translatesAutoresizingMaskIntoConstraints = false
            for episode in day.episodes {
                let card = AnimeTimelineCardView(episode: episode) { [weak self] in
                    self?.openSeason(episode.seasonID)
                }
                cards.addArrangedSubview(card)
            }
            root.addArrangedSubview(AnimeInsetView(content: cards, insets: UIEdgeInsets(top: 10, left: 14, bottom: 24, right: 14)))
        } else {
            root.addArrangedSubview(AnimeEmptyHintView(icon: "moon.zzz", title: "当天没有番剧更新", message: "换一天看看吧"))
        }
        return root
    }

    private func makeDayPicker() -> UIView {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let activeDate = model.animeActiveDay?.date
        for day in model.animeTimeline {
            let chip = AnimeDayChipView(day: day, selected: activeDate == day.date) { [weak self] in
                self?.model.selectAnimeDay(day.date)
            }
            stack.addArrangedSubview(chip)
        }
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.heightAnchor.constraint(equalToConstant: 54),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -14),
            stack.centerYAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerYAnchor),
        ])
        return scroll
    }

    private func makeRankContent() -> UIView {
        if model.animeRankItems.isEmpty {
            return AnimeEmptyHintView(icon: "chart.bar", title: "暂无排行榜数据", message: "稍后刷新试试")
        }
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        for item in model.animeRankItems {
            let row = AnimeRankRowView(item: item) { [weak self] in
                self?.openSeason(item.seasonID)
            }
            stack.addArrangedSubview(row)
        }
        return AnimeInsetView(content: stack, insets: UIEdgeInsets(top: 8, left: 8, bottom: 24, right: 8))
    }

    // MARK: - 交互

    private func openSeason(_ seasonID: Int64) {
        navigationController?.pushViewController(MobileAnimeSeasonViewController(seasonID: seasonID), animated: true)
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadAnimeFeed(reset: true)
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }
}
