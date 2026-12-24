import UIKit

/// 动态 tab 根页（UIKit 版）：顶部「视频 / 关注」分段 + 最常访问头像条 +
/// 动态流（视频 16:9 卡 / 图文卡）；骨架、空态、登录门槛、失败与下拉刷新、触底加载。
final class MobileDynamicViewController: UIViewController, UIScrollViewDelegate {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }

    // MARK: 状态

    private var segment: BiliDynamicSegment = .video
    private var hiddenIDs = Set<String>()
    private let wait = MobileWaitMachine()
    private var waitKey: MobileWaitKey?
    private var lastWaitPhase: MobileWaitPhase = .idle

    private var requestedMid: Int64?
    private var didLoadForCore = false
    private var loadMoreInFlight = false

    private var frequentSignature = "\u{0}"
    private var feedSignature = "\u{0}"
    private var cardViews: [String: (card: DynamicCard, view: DynamicFeedCardView)] = [:]

    // MARK: 视图

    private let offlineBanner = OfflineBannerView()
    private let segmentBar = DynamicSegmentBarView()
    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private let frequentHost = UIView()
    private let gapView = UIView()
    private let feedHost = UIStackView()
    private let loginHost = UIView()
    private let doubleTapBridge = DynamicDoubleTapBridge()

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background
        buildUI()
        armModel()
        applyModel()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.doubleTapBridge.attach(to: self.view.window)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        doubleTapBridge.attach(to: view.window)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBottomInset()
        autoLoadMoreIfContentFits()
    }

    /// 底部给玻璃标签栏（含安全区）留位置：最后一条动态不能被标签栏压住。
    private func updateBottomInset() {
        let tabHeight = tabBarController?.tabBar.bounds.height ?? 0
        let safeBottom = view.safeAreaInsets.bottom
        let bottom = max(tabHeight + safeBottom, AppleUI.Metric.contentBottomInset)
        if abs(scrollView.contentInset.bottom - bottom) > 0.5 {
            scrollView.contentInset.bottom = bottom
            scrollView.verticalScrollIndicatorInsets.bottom = bottom
        }
    }

    // MARK: 构建界面

    private func buildUI() {
        offlineBanner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(offlineBanner)

        segmentBar.translatesAutoresizingMaskIntoConstraints = false
        segmentBar.onSelect = { [weak self] newValue in self?.selectSegment(newValue) }
        segmentBar.setSelected(segment)
        view.addSubview(segmentBar)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        scrollView.delegate = self
        view.addSubview(scrollView)

        refreshControl.tintColor = AppleUI.Role.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        gapView.translatesAutoresizingMaskIntoConstraints = false
        gapView.backgroundColor = AppleUI.Role.background
        gapView.heightAnchor.constraint(equalToConstant: AppleUI.Metric.cardSpacing).isActive = true

        frequentHost.translatesAutoresizingMaskIntoConstraints = false
        feedHost.axis = .vertical
        feedHost.alignment = .fill
        feedHost.spacing = 0
        feedHost.translatesAutoresizingMaskIntoConstraints = false

        loginHost.translatesAutoresizingMaskIntoConstraints = false
        loginHost.heightAnchor.constraint(equalToConstant: 420).isActive = true
        let gate = LoginGateView(
            icon: "bolt.horizontal.circle",
            title: "登录后查看关注动态",
            message: "关注的人发新视频会出现在这里",
            showsAppMark: false,
            onLogin: { [weak self] in self?.model.presentLogin() }
        )
        loginHost.addSubview(gate)
        NSLayoutConstraint.activate([
            gate.leadingAnchor.constraint(equalTo: loginHost.leadingAnchor),
            gate.trailingAnchor.constraint(equalTo: loginHost.trailingAnchor),
            gate.centerYAnchor.constraint(equalTo: loginHost.centerYAnchor),
            gate.topAnchor.constraint(greaterThanOrEqualTo: loginHost.topAnchor, constant: 20),
            gate.bottomAnchor.constraint(lessThanOrEqualTo: loginHost.bottomAnchor, constant: -20),
        ])

        contentStack.addArrangedSubview(frequentHost)
        contentStack.addArrangedSubview(gapView)
        contentStack.addArrangedSubview(feedHost)
        contentStack.addArrangedSubview(loginHost)

        NSLayoutConstraint.activate([
            offlineBanner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            offlineBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            offlineBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            segmentBar.topAnchor.constraint(equalTo: offlineBanner.bottomAnchor),
            segmentBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            segmentBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            segmentBar.heightAnchor.constraint(equalToConstant: 40),

            scrollView.topAnchor.constraint(equalTo: segmentBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentStack.bottomAnchor.constraint(
                equalTo: scrollView.contentLayoutGuide.bottomAnchor,
                constant: -AppleUI.Metric.contentBottomInset
            ),
        ])
    }

    // MARK: 模型观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.hasAccount
            _ = self.model.activeAccount?.mid
            _ = self.model.biliDynamicVideo
            _ = self.model.biliDynamicFollow
            _ = self.model.biliFrequentUPs
            _ = self.wait.phase
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func syncWait(pending: Bool, failed: Bool) {
        let key = MobileWaitKey(pending: pending, failed: failed)
        if waitKey != key {
            waitKey = key
            wait.update(pending: pending, failed: failed)
        }
        let phase = wait.phase
        if phase != lastWaitPhase {
            if phase == .failed {
                MobileHaptics.error()
            }
            lastWaitPhase = phase
        }
    }

    private func applyModel() {
        let hasAccount = model.hasAccount
        segmentBar.setSelected(segment)

        loginHost.isHidden = hasAccount
        gapView.isHidden = !hasAccount
        frequentHost.isHidden = !hasAccount
        feedHost.isHidden = !hasAccount
        scrollView.refreshControl = hasAccount ? refreshControl : nil

        guard hasAccount else {
            requestedMid = nil
            didLoadForCore = false
            waitKey = nil
            return
        }

        // 与 SwiftUI `.task(id: model.activeAccount?.mid)` 对应：账号/核心就绪后拉最常访问 + 当前段动态。
        let mid = model.activeAccount?.mid
        if model.coreState == .ready, mid != requestedMid || !didLoadForCore {
            requestedMid = mid
            didLoadForCore = true
            let seg = segment
            Task { [weak self] in
                guard let self else { return }
                await self.model.loadBiliFrequentUPs()
                await self.model.loadBiliDynamic(segment: seg)
            }
        }

        let state = model.biliDynamicState(segment)
        let pending = state.isLoading && state.cards.isEmpty
        let failed = state.error != nil
        syncWait(pending: pending, failed: failed)

        let frequent = model.biliFrequentUPs
        let fSig = "\(segment.rawValue)|" + frequent.map {
            "\($0.mid)#\($0.name)#\($0.avatarURL?.absoluteString ?? "")"
        }.joined(separator: ",")
        if fSig != frequentSignature {
            frequentSignature = fSig
            rebuildFrequent(frequent)
        }

        let visibleCards = state.cards.filter { !hiddenIDs.contains($0.id) }
        let phase = wait.phase
        let mode: String
        switch phase {
        case .failed:
            mode = visibleCards.isEmpty ? "fail" : "banner"
        case .skeleton:
            mode = "skeleton"
        case .waiting:
            mode = "waiting"
        case .idle:
            mode = visibleCards.isEmpty ? "empty" : "cards"
        }
        let cardsSig = visibleCards.map {
            "\($0.id)#\($0.likeCount)#\($0.commentCount)#\($0.forwardCount)#\($0.isLiked)"
        }.joined(separator: ",")
        let sig = "\(segment.rawValue)|\(mode)|\(state.isLoadingMore)|\(cardsSig)"
        if sig != feedSignature {
            feedSignature = sig
            rebuildFeed(mode: mode, cards: visibleCards, isLoadingMore: state.isLoadingMore)
        }
    }

    // MARK: 分段切换

    private func selectSegment(_ newValue: BiliDynamicSegment) {
        guard newValue != segment else { return }
        segment = newValue
        MobileHaptics.selection()
        MobileDoubleTapCoordinator.shared.reset()
        segmentBar.setSelected(newValue)
        frequentSignature = "\u{0}"
        feedSignature = "\u{0}"
        if model.hasAccount {
            let seg = newValue
            Task { [weak self] in
                await self?.model.loadBiliDynamic(segment: seg)
            }
        }
        applyModel()
    }

    // MARK: 最常访问

    private func rebuildFrequent(_ ups: [FollowingUP]) {
        frequentHost.subviews.forEach { $0.removeFromSuperview() }
        guard !ups.isEmpty else {
            frequentHost.isHidden = true
            return
        }
        frequentHost.isHidden = false

        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        let titleLabel = UILabel.bili("最常访问", .frequentTitle, color: BiliUI.ink)
        header.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
        ])
        if segment == .follow {
            let more = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
                guard let self else { return }
                self.navigationController?.pushViewController(MobileFollowingViewController(), animated: true)
            })
            let moreLabel = UILabel.bili("更多", .summary13, color: BiliUI.ink2)
            let chevron = UIImageView(image: UIImage(
                systemName: "chevron.right",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            ))
            chevron.tintColor = BiliUI.ink2
            chevron.contentMode = .scaleAspectFit
            chevron.translatesAutoresizingMaskIntoConstraints = false
            let stack = UIStackView(arrangedSubviews: [moreLabel, chevron])
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = 2
            stack.isUserInteractionEnabled = false
            stack.translatesAutoresizingMaskIntoConstraints = false
            more.addFilling(stack)
            more.isAccessibilityElement = true
            more.accessibilityLabel = "更多关注"
            more.accessibilityTraits = .button
            header.addSubview(more)
            NSLayoutConstraint.activate([
                more.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
                more.centerYAnchor.constraint(equalTo: header.centerYAnchor),
                more.heightAnchor.constraint(equalToConstant: 44),
            ])
        }
        frequentHost.addSubview(header)

        let rail = FrequentAvatarRailView()
        rail.configure(ups: ups) { [weak self] up in
            guard let self else { return }
            let route = MobileUPRoute(mid: up.mid, name: up.name, avatarURL: up.avatarURL)
            self.navigationController?.pushViewController(MobileUpSpaceViewController(route: route), animated: true)
        }
        frequentHost.addSubview(rail)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: frequentHost.topAnchor, constant: 2),
            header.leadingAnchor.constraint(equalTo: frequentHost.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: frequentHost.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 16),

            rail.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            rail.leadingAnchor.constraint(equalTo: frequentHost.leadingAnchor),
            rail.trailingAnchor.constraint(equalTo: frequentHost.trailingAnchor),
            rail.heightAnchor.constraint(equalToConstant: 82),
            rail.bottomAnchor.constraint(equalTo: frequentHost.bottomAnchor, constant: -13),
        ])
    }

    // MARK: 动态流

    private func rebuildFeed(mode: String, cards: [DynamicCard], isLoadingMore: Bool) {
        feedHost.arrangedSubviews.forEach {
            feedHost.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        switch mode {
        case "fail":
            let container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
            let state = FailureStateView(onRetry: { [weak self] in self?.retryDynamic() })
            container.addSubview(state)
            NSLayoutConstraint.activate([
                state.topAnchor.constraint(equalTo: container.topAnchor, constant: 110),
                state.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                state.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                state.heightAnchor.constraint(equalToConstant: 96),
                state.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
            feedHost.addArrangedSubview(container)

        case "banner":
            feedHost.addArrangedSubview(FailureBannerView(onRetry: { [weak self] in self?.retryDynamic() }))
            addCards(cards, isLoadingMore: isLoadingMore)

        case "skeleton":
            feedHost.addArrangedSubview(DynamicSkeletonView())
            feedHost.addArrangedSubview(makeGap())
            feedHost.addArrangedSubview(DynamicSkeletonView())
            feedHost.addArrangedSubview(makeGap())

        case "waiting":
            let spacer = UIView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 80).isActive = true
            feedHost.addArrangedSubview(spacer)

        case "empty":
            let container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
            let state = DynamicMessageStateView(
                icon: "play.rectangle",
                title: segment == .video ? "还没有视频动态" : "还没有关注动态",
                message: segment == .video ? "关注的人投稿视频时会出现在这里" : "关注的人发动态时会出现在这里"
            )
            container.addSubview(state)
            NSLayoutConstraint.activate([
                state.topAnchor.constraint(equalTo: container.topAnchor, constant: 110),
                state.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                state.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                state.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
            feedHost.addArrangedSubview(container)

        default:
            addCards(cards, isLoadingMore: isLoadingMore)
        }
    }

    private func addCards(_ cards: [DynamicCard], isLoadingMore: Bool) {
        for card in cards {
            let view: DynamicFeedCardView
            if let existing = cardViews[card.id], existing.card == card {
                view = existing.view
            } else {
                view = makeCardView(card)
                cardViews[card.id] = (card, view)
            }
            // 卡片自带底部通栏发丝线，卡间不再插间隔。
            feedHost.addArrangedSubview(view)
        }
        if isLoadingMore {
            let host = UIView()
            host.translatesAutoresizingMaskIntoConstraints = false
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = AppleUI.Role.brand
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.startAnimating()
            host.addSubview(spinner)
            NSLayoutConstraint.activate([
                host.heightAnchor.constraint(equalToConstant: 52),
                spinner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                spinner.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            ])
            feedHost.addArrangedSubview(host)
        }
    }

    private func makeCardView(_ card: DynamicCard) -> DynamicFeedCardView {
        DynamicFeedCardView(
            card: card,
            onOpenVideo: { [weak self] video in self?.openVideo(video, card: card) },
            onOpenUP: { [weak self] author in self?.openUP(author) },
            onOpenCard: { [weak self] in self?.openDetail(card) },
            onHide: { [weak self] in self?.hideCard(card) },
            onRefresh: { [weak self] in self?.refreshDynamic() }
        )
    }

    private func makeGap() -> UIView {
        let gap = UIView()
        gap.translatesAutoresizingMaskIntoConstraints = false
        gap.backgroundColor = AppleUI.Role.background
        gap.heightAnchor.constraint(equalToConstant: AppleUI.Metric.cardSpacing).isActive = true
        return gap
    }

    // MARK: 交互

    private func openVideo(_ video: DynamicVideoAttachment, card: DynamicCard) {
        let item = VideoItem(
            dynamicVideo: video,
            ownerName: card.author.name,
            ownerFaceURL: card.author.avatarURL,
            ownerMid: card.author.mid
        )
        model.prefetchPlayback(item)
        shell.presentPlayer(item)
    }

    private func openUP(_ author: DynamicAuthor) {
        guard let mid = author.mid else { return }
        let route = MobileUPRoute(mid: mid, name: author.name, avatarURL: author.avatarURL)
        navigationController?.pushViewController(MobileUpSpaceViewController(route: route), animated: true)
    }

    private func openDetail(_ card: DynamicCard) {
        let detail = MobileDynamicDetailViewController(card: card)
        navigationController?.pushViewController(detail, animated: true)
    }

    private func hideCard(_ card: DynamicCard) {
        hiddenIDs.insert(card.id)
        MobileDoubleTapCoordinator.shared.reset()
        applyModel()
    }

    private func refreshDynamic() {
        let seg = segment
        Task { [weak self] in
            await self?.model.loadBiliDynamic(segment: seg, force: true)
        }
    }

    private func retryDynamic() {
        wait.retry()
        let seg = segment
        Task { [weak self] in
            await self?.model.loadBiliDynamic(segment: seg, force: true)
        }
        applyModel()
    }

    @objc private func handleRefresh() {
        guard model.hasAccount else {
            refreshControl.endRefreshing()
            return
        }
        let seg = segment
        Task { [weak self] in
            guard let self else { return }
            await self.model.loadBiliFrequentUPs(force: true)
            await self.model.loadBiliDynamic(segment: seg, force: true)
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }

    // MARK: 触底加载

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === self.scrollView else { return }
        let state = model.biliDynamicState(segment)
        guard model.hasAccount, !state.cards.isEmpty, state.hasMore,
              !state.isLoading, !state.isLoadingMore, !loadMoreInFlight else { return }
        let remaining = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if remaining < 240 {
            triggerLoadMore()
        }
    }

    private func autoLoadMoreIfContentFits() {
        guard model.hasAccount else { return }
        let state = model.biliDynamicState(segment)
        guard !state.cards.isEmpty, state.hasMore, !state.isLoading, !state.isLoadingMore, !loadMoreInFlight else { return }
        if scrollView.contentSize.height <= scrollView.bounds.height + 1 {
            triggerLoadMore()
        }
    }

    private func triggerLoadMore() {
        let state = model.biliDynamicState(segment)
        guard model.hasAccount, state.hasMore, !state.isLoading, !state.isLoadingMore, !loadMoreInFlight else { return }
        loadMoreInFlight = true
        let seg = segment
        Task { [weak self] in
            guard let self else { return }
            await self.model.loadMoreBiliDynamic(segment: seg)
            self.loadMoreInFlight = false
        }
    }
}

// MARK: - 分段条（高 40）

/// 居中「视频 / 关注」两段：选中 17 semibold pink + 36×3 下划线，未选 15 medium ink2，间距 28.5。
final class DynamicSegmentBarView: UIView {
    var onSelect: ((BiliDynamicSegment) -> Void)?

    private let videoButton = DynamicSegmentButton(title: BiliDynamicSegment.video.title)
    private let followButton = DynamicSegmentButton(title: BiliDynamicSegment.follow.title)

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        videoButton.addAction(UIAction { [weak self] _ in
            self?.onSelect?(.video)
        }, for: .touchUpInside)
        followButton.addAction(UIAction { [weak self] _ in
            self?.onSelect?(.follow)
        }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [videoButton, followButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 28.5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.heightAnchor.constraint(equalToConstant: 40),
        ])
        setSelected(.video)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSelected(_ segment: BiliDynamicSegment) {
        videoButton.setSelected(segment == .video)
        followButton.setSelected(segment == .follow)
    }
}

private final class DynamicSegmentButton: DynamicHitControl {
    private let label = UILabel()
    private let underline = UIView()

    init(title: String) {
        super.init(pressScale: nil, haptic: false, onTap: nil)
        label.text = title
        label.translatesAutoresizingMaskIntoConstraints = false
        label.isUserInteractionEnabled = false
        underline.backgroundColor = BiliUI.pink
        underline.layer.cornerRadius = 1.5
        underline.layer.cornerCurve = .continuous
        underline.translatesAutoresizingMaskIntoConstraints = false
        underline.isUserInteractionEnabled = false
        addSubview(label)
        addSubview(underline)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 36),
            heightAnchor.constraint(equalToConstant: 40),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -7),
            underline.centerXAnchor.constraint(equalTo: centerXAnchor),
            underline.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            underline.widthAnchor.constraint(equalToConstant: 36),
            underline.heightAnchor.constraint(equalToConstant: 3),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSelected(_ selected: Bool) {
        label.font = BiliTextStyle.segTab(selected).uiFont()
        label.textColor = selected ? BiliUI.pink : BiliUI.ink2
        underline.isHidden = !selected
        accessibilityTraits = selected ? [.button, .selected] : .button
    }
}

// MARK: - 最常访问头像条（正交连续滚动）

/// 最常访问头像条：48×82 头像卡、间距 21、左右边距 18，正交 `.continuous` 滚动，
/// 与首页货架共用 `ShelfLayout`，不套 UIScrollView + UIStackView。
private final class FrequentAvatarRailView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private let collectionView: UICollectionView
    private var ups: [FollowingUP] = []
    private var onSelect: ((FollowingUP) -> Void)?

    init() {
        let collectionView = UICollectionView(
            frame: .zero,
            collectionViewLayout: ShelfLayout.horizontalShelf(
                itemWidth: 48,
                itemHeight: 82,
                spacing: 21,
                insets: NSDirectionalEdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18)
            )
        )
        self.collectionView = collectionView
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(FrequentAvatarCell.self, forCellWithReuseIdentifier: FrequentAvatarCell.reuseID)
        addFilling(collectionView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(ups: [FollowingUP], onSelect: @escaping (FollowingUP) -> Void) {
        self.ups = ups
        self.onSelect = onSelect
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        ups.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: FrequentAvatarCell.reuseID,
            for: indexPath
        ) as! FrequentAvatarCell
        cell.configure(up: ups[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect?(ups[indexPath.item])
    }
}

private final class FrequentAvatarCell: UICollectionViewCell {
    static let reuseID = "FrequentAvatarCell"
    private let avatar = RemoteImageView()
    private var name: DynamicFrequentNameView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        avatar.placeholderIcon = "person.crop.circle.fill"
        avatar.backgroundColor = BiliUI.skeletonFill
        avatar.layer.cornerRadius = 24
        avatar.layer.cornerCurve = .continuous
        avatar.clipsToBounds = true
        avatar.isUserInteractionEnabled = false
        avatar.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(avatar)
        NSLayoutConstraint.activate([
            avatar.topAnchor.constraint(equalTo: contentView.topAnchor),
            avatar.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 48),
            avatar.heightAnchor.constraint(equalToConstant: 48),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(up: FollowingUP) {
        avatar.setImage(url: up.avatarURL)
        name?.removeFromSuperview()
        let label = DynamicFrequentNameView(text: up.name)
        label.isUserInteractionEnabled = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: avatar.bottomAnchor, constant: 6),
            label.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
        ])
        name = label
        isAccessibilityElement = true
        accessibilityLabel = up.name
        accessibilityTraits = .button
    }
}
