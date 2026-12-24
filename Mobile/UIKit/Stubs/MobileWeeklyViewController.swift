import UIKit

/// 每周必看页（批次三规格 §3，UIKit 版）：统一页头 + 副标题「本期精选 · 每期周五更新」
/// + 条目卡列表 + 底部进度。数据用 `PlaceholderData.weeklyEntries`。
final class MobileWeeklyViewController: UIViewController {

    private let contentHost = UIView()
    private let subtitleBar = UIView()
    private var header: LandingHeaderView!

    private var isLoading = true
    private var hasError = false
    private var entries: [PlaceholderData.WeeklyEntry] = []

    private var contentSignature = "\u{0}"
    private var loadTask: Task<Void, Never>?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas

        header = LandingHeaderView(title: "每周必看", onBack: { [weak self] in
            self?.goBack()
        })
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(contentHost)

        // 副标题条：固定在页头下方（不随列表滚动），避免文字被页头切掉半行。
        subtitleBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(subtitleBar)
        let subtitle = UILabel.bili(LandingCopy.weeklySubtitle, .caption, color: BiliUI.ink3)
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        subtitleBar.addSubview(subtitle)
        NSLayoutConstraint.activate([
            subtitle.topAnchor.constraint(equalTo: subtitleBar.topAnchor, constant: 10),
            subtitle.leadingAnchor.constraint(equalTo: subtitleBar.leadingAnchor, constant: 16),
            subtitle.trailingAnchor.constraint(lessThanOrEqualTo: subtitleBar.trailingAnchor, constant: -16),
            subtitle.bottomAnchor.constraint(equalTo: subtitleBar.bottomAnchor, constant: -10),
        ])

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            subtitleBar.topAnchor.constraint(equalTo: header.bottomAnchor),
            subtitleBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            subtitleBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentHost.topAnchor.constraint(equalTo: subtitleBar.bottomAnchor),
            contentHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        render()
        loadTask = Task { [weak self] in await self?.load() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    private func goBack() {
        if let nav = navigationController, nav.viewControllers.first !== self {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    // MARK: 渲染

    private func render() {
        let ids = entries.map(\.id).map(String.init).joined(separator: ",")
        let signature = "\(LandingDebug.state ?? "")|\(isLoading)|\(hasError)|\(entries.count)|\(ids)"
        guard signature != contentSignature else { return }
        contentSignature = signature

        contentHost.subviews.forEach { $0.removeFromSuperview() }

        if LandingDebug.forceError {
            pinState(LandingErrorView { [weak self] in
                Task { await self?.load() }
            })
        } else if LandingDebug.forceEmpty {
            pinState(emptyState())
        } else if isLoading {
            pinFilling(makeSkeleton())
        } else if hasError {
            pinState(LandingErrorView { [weak self] in
                Task { await self?.load() }
            })
        } else if entries.isEmpty {
            pinState(emptyState())
        } else {
            pinFilling(makeList())
        }
    }

    private func emptyState() -> UIView {
        LandingStateView(
            icon: "calendar",
            title: LandingCopy.weeklyEmptyTitle,
            subtitle: LandingCopy.weeklyEmptyAction
        )
    }

    private func pinState(_ state: UIView) {
        state.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: contentHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
        ])
    }

    private func pinFilling(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: contentHost.topAnchor),
            child.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            child.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
        ])
    }

    // MARK: 列表

    private func makeList() -> UIView {
        let scroll = discoverScrollView()
        // 副标题紧贴页头：不让系统自动调整内边距，否则文字会被页头切掉半行。
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.contentInset = .zero
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(handleRefresh(_:)), for: .valueChanged)
        scroll.refreshControl = refresh

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0

        // 副标题已固定在页头下方（subtitleBar），列表里不再重复。

        // 10pt 灰带
        let band = UIView()
        band.translatesAutoresizingMaskIntoConstraints = false
        band.backgroundColor = BiliUI.canvasAlt
        band.heightAnchor.constraint(equalToConstant: 10).isActive = true
        stack.addArrangedSubview(band)

        // 条目卡
        let cardsHost = UIView()
        cardsHost.translatesAutoresizingMaskIntoConstraints = false
        let cards = UIStackView()
        cards.axis = .vertical
        cards.alignment = .fill
        cards.spacing = 12
        cards.translatesAutoresizingMaskIntoConstraints = false
        for (index, entry) in entries.enumerated() {
            cards.addArrangedSubview(WeeklyEntryCardView(index: index, entry: entry))
        }
        cardsHost.addSubview(cards)
        NSLayoutConstraint.activate([
            cards.topAnchor.constraint(equalTo: cardsHost.topAnchor, constant: 12),
            cards.leadingAnchor.constraint(equalTo: cardsHost.leadingAnchor, constant: 16),
            cards.trailingAnchor.constraint(equalTo: cardsHost.trailingAnchor, constant: -16),
            cards.bottomAnchor.constraint(equalTo: cardsHost.bottomAnchor),
        ])
        stack.addArrangedSubview(cardsHost)

        // 底部进度
        let progressHost = UIView()
        progressHost.translatesAutoresizingMaskIntoConstraints = false
        let progress = WeeklyProgressView(
            watched: PlaceholderData.weeklyWatchedCount,
            total: entries.count
        )
        progressHost.addSubview(progress)
        NSLayoutConstraint.activate([
            progress.topAnchor.constraint(equalTo: progressHost.topAnchor, constant: 16),
            progress.leadingAnchor.constraint(equalTo: progressHost.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: progressHost.trailingAnchor),
            progress.bottomAnchor.constraint(equalTo: progressHost.bottomAnchor, constant: -24),
        ])
        stack.addArrangedSubview(progressHost)

        discoverPinScrollContent(stack, in: scroll)
        return scroll
    }

    private func makeSkeleton() -> UIView {
        let scroll = discoverScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        for _ in 0..<3 {
            stack.addArrangedSubview(WeeklySkeletonCardView())
        }
        discoverPinScrollContent(stack, in: scroll, horizontalInset: 16, topInset: 26)
        return scroll
    }

    @objc private func handleRefresh(_ sender: UIRefreshControl) {
        loadTask?.cancel()
        loadTask = Task { [weak self, weak sender] in
            await self?.load()
            sender?.endRefreshing()
        }
    }

    // MARK: 加载

    private func load() async {
        isLoading = true
        hasError = false
        render()

        // 本页目前是整页占位（规格 §0）：以后接真接口只换 `PlaceholderData` 里的数组。
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        entries = PlaceholderData.weeklyEntries
        isLoading = false
        render()
    }
}
