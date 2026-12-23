import UIKit

/// 分区页（UIKit 版）：点首页分区标题进来。单列纵向大卡（16:9 封面 + 标题 + 副行），
/// 原生导航栏 + 大标题。
final class MobileHomeSectionListViewController: UIViewController {

    private let section: MobileHomeSection
    private let initialEntries: [MobileHomeEntry]
    private let shell: MobileUIShell
    private var model: AppModel { shell.model }

    private let loader = MobileHomeSectionsModel()
    private let featuredWait = MobileWaitMachine()

    private let scrollView = UIScrollView()
    private let bodyHost = UIView()

    private var bodySignature = "\u{0}"
    private var waitTrackers: [String: WaitTracker] = [:]
    private var lastCoreState: CoreState?
    private var didArm = false

    private struct WaitTracker {
        var key: MobileWaitKey?
        var phase: MobileWaitPhase = .idle
    }

    init(section: MobileHomeSection, entries: [MobileHomeEntry], shell: MobileUIShell) {
        self.section = section
        self.initialEntries = entries
        self.shell = shell
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.bg
        navigationItem.title = section.title
        navigationItem.largeTitleDisplayMode = .always

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        bodyHost.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(bodyHost)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            bodyHost.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            bodyHost.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppleUI.Metric.contentBottomInset),
            bodyHost.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            bodyHost.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),
        ])

        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: 打开视频

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }

    // MARK: 观察

    private func armModel() {
        guard !didArm else { return }
        didArm = true
        armObservation()
    }

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.videos
            _ = self.model.isLoading
            _ = self.model.errorMessage
            _ = self.model.hasAccount
            _ = self.loader.latest
            _ = self.loader.ranking
            _ = self.loader.follow
            _ = self.loader.latestPending
            _ = self.loader.latestFailed
            _ = self.loader.rankingPending
            _ = self.loader.rankingFailed
            _ = self.loader.followPending
            _ = self.loader.followFailed
            _ = self.loader.latestWait.phase
            _ = self.loader.rankingWait.phase
            _ = self.loader.followWait.phase
            _ = self.featuredWait.phase
        }, onChange: { [weak self] in
            self?.armObservation()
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
        // 首次核心就绪时按分区补拉一次（与 SwiftUI 的 task(id: coreState) 一致）。
        let coreState = model.coreState
        if coreState == .ready, lastCoreState != .ready {
            lastCoreState = coreState
            Task { [weak self] in
                guard let self else { return }
                await self.loadIfNeeded()
            }
        } else {
            lastCoreState = coreState
        }

        let pending: Bool
        let failed: Bool
        let entries: [MobileHomeEntry]
        let hasContent: Bool
        let machine: MobileWaitMachine
        let retry: () -> Void
        let hasAccount = model.hasAccount

        switch section {
        case .featured:
            entries = Array(model.videos.prefix(30)).map { MobileHomeEntry(video: $0) }
            pending = model.isLoading
            failed = model.errorMessage != nil
            machine = featuredWait
            hasContent = !entries.isEmpty
            retry = { [weak self] in
                guard let self else { return }
                Task { await self.model.loadHome() }
            }
        case .latest:
            entries = loader.latest.isEmpty ? initialEntries : loader.latest
            pending = loader.latestPending
            failed = loader.latestFailed
            machine = loader.latestWait
            hasContent = !entries.isEmpty
            retry = { [weak self] in
                guard let self else { return }
                Task { await self.loader.loadLatest(model: self.model) }
            }
        case .ranking:
            entries = loader.ranking.isEmpty ? initialEntries : loader.ranking
            pending = loader.rankingPending
            failed = loader.rankingFailed
            machine = loader.rankingWait
            hasContent = !entries.isEmpty
            retry = { [weak self] in
                guard let self else { return }
                Task { await self.loader.loadRanking(model: self.model) }
            }
        case .follow:
            entries = loader.follow.isEmpty ? initialEntries : loader.follow
            pending = hasAccount ? loader.followPending : false
            failed = hasAccount ? loader.followFailed : false
            machine = loader.followWait
            hasContent = !entries.isEmpty
            retry = { [weak self] in
                guard let self else { return }
                Task { await self.loader.loadFollow(model: self.model) }
            }
        }

        syncWait("section", machine: machine, pending: pending, failed: failed)

        let entriesKey = entries.map { "\($0.id)#\($0.viewText)#\($0.rank ?? 0)" }.joined(separator: ",")
        let phaseKey: String
        switch machine.phase {
        case .idle: phaseKey = "idle"
        case .waiting: phaseKey = "waiting"
        case .skeleton: phaseKey = "skeleton"
        case .failed: phaseKey = "failed"
        }
        let signature = "\(section.rawValue)|\(phaseKey)|\(hasAccount)|\(hasContent)|\(entriesKey)"
        guard signature != bodySignature else { return }
        bodySignature = signature
        rebuildBody(phase: machine.phase, entries: entries, hasContent: hasContent, hasAccount: hasAccount, retry: retry)
    }

    private func rebuildBody(
        phase: MobileWaitPhase,
        entries: [MobileHomeEntry],
        hasContent: Bool,
        hasAccount: Bool,
        retry: @escaping () -> Void
    ) {
        bodyHost.subviews.forEach { $0.removeFromSuperview() }

        // 未登录的「关注更新」：登录引导卡，不显示空列表。
        if section == .follow, !hasAccount {
            let container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
            let prompt = HomeLoginPromptCardView { [weak self] in
                self?.model.presentLogin()
            }
            container.addSubview(prompt)
            NSLayoutConstraint.activate([
                prompt.topAnchor.constraint(equalTo: container.topAnchor, constant: 40),
                prompt.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                prompt.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
            pinBody(container)
            return
        }

        let view: UIView
        switch phase {
        case .failed:
            if hasContent {
                let stack = UIStackView()
                stack.axis = .vertical
                stack.spacing = 0
                stack.alignment = .fill
                stack.addArrangedSubview(FailureBannerView(onRetry: retry))
                stack.addArrangedSubview(makeCards(entries))
                view = stack
            } else {
                let container = UIView()
                container.translatesAutoresizingMaskIntoConstraints = false
                container.heightAnchor.constraint(equalToConstant: 120).isActive = true
                container.addFilling(FailureStateView(onRetry: retry))
                view = container
            }
        case .skeleton:
            view = HomeLargeCardSkeletonView()
        case .waiting:
            let spacer = UIView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 120).isActive = true
            view = spacer
        case .idle:
            if entries.isEmpty {
                let container = UIView()
                container.translatesAutoresizingMaskIntoConstraints = false
                let label = UILabel(
                    text: "暂无内容",
                    font: AppleUI.font(AppleUI.Typeface.caption),
                    color: AppleUI.label3,
                    alignment: .center
                )
                container.addSubview(label)
                NSLayoutConstraint.activate([
                    label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                    label.topAnchor.constraint(equalTo: container.topAnchor, constant: 28),
                    label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -28),
                ])
                view = container
            } else {
                view = makeCards(entries)
            }
        }
        pinBody(view)
    }

    private func makeCards(_ entries: [MobileHomeEntry]) -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = AppleUI.Metric.cardSpacing
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        for entry in entries {
            let card = HomeLargeVideoCardView(entry: entry) { [weak self] in
                self?.openVideo(entry.video)
            }
            stack.addArrangedSubview(card)
        }
        return stack
    }

    private func pinBody(_ view: UIView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        bodyHost.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: bodyHost.topAnchor),
            view.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
        ])
    }

    // MARK: 加载

    private func loadIfNeeded() async {
        switch section {
        case .featured:
            if model.videos.isEmpty, !model.isLoading, model.coreState == .ready {
                await model.loadHome()
            }
        case .latest:
            if loader.latest.isEmpty, initialEntries.isEmpty {
                await loader.loadLatest(model: model)
            }
        case .ranking:
            if loader.ranking.isEmpty, initialEntries.isEmpty {
                await loader.loadRanking(model: model)
            }
        case .follow:
            if loader.follow.isEmpty, initialEntries.isEmpty, model.hasAccount {
                await loader.loadFollow(model: model)
            }
        }
    }
}
