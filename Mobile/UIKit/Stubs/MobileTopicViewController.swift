import UIKit

/// 话题详情（UIKit 版）：系统导航栏 inline「话题」；彩色话题头卡（名称 / 描述 / 刷新 / 统计）
/// + 「最新动态」+ 动态流（动态卡 + 无限滚动页脚）；整页可下拉刷新。
final class MobileTopicViewController: UIViewController, UIScrollViewDelegate {

    private let topic: TopicSquareItem
    private var model: AppModel { MobileUIShell.shared.model }

    private let scrollView = discoverScrollView()
    private let headerHost = UIView()
    private let headingHost = UIView()
    private let headingCountLabel = UILabel.bili(nil, .meta, color: AppThemeUI.secondary)
    private let errorHost = UIView()
    private let contentHost = UIView()
    private var footer: InfiniteFooterView?

    private var headerSignature = "\u{0}"
    private var headingSignature = "\u{0}"
    private var errorSignature = "\u{0}"
    private var contentSignature = "\u{0}"

    init(topic: TopicSquareItem) {
        self.topic = topic
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "话题"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal

        buildScroll()
        armModel()
        applyModel()

        if model.activeTopic?.id != topic.id {
            model.openTopic(topic)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationItem.title = "话题"
        navigationItem.largeTitleDisplayMode = .never
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // 从本页返回（不是推入子页）时关闭话题。
        if isMovingFromParent, model.activeTopic?.id == topic.id {
            model.closeTopic()
        }
    }

    // MARK: 构建

    private func buildScroll() {
        scrollView.delegate = self
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(handleRefresh(_:)), for: .valueChanged)
        scrollView.refreshControl = refresh

        // 「最新动态」标题 + 数量
        let headingTitle = UILabel(
            text: "最新动态",
            font: AppleUI.font(size: 17, weight: .bold),
            color: AppThemeUI.text
        )
        headingCountLabel.isHidden = true
        let headingRow = UIStackView(arrangedSubviews: [headingTitle, headingCountLabel, UIView()])
        headingRow.axis = .horizontal
        headingRow.alignment = .center
        headingRow.spacing = 8
        headingRow.translatesAutoresizingMaskIntoConstraints = false
        headingHost.addFilling(headingRow)

        errorHost.translatesAutoresizingMaskIntoConstraints = false
        errorHost.isHidden = true

        let stack = UIStackView(arrangedSubviews: [headerHost, headingHost, errorHost, contentHost])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 16
        discoverPinScrollContent(
            stack,
            in: scrollView,
            horizontalInset: 14,
            topInset: 14,
            bottomInset: 24
        )
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.topicDetail
            _ = self.model.topicFeedCards
            _ = self.model.isLoadingTopicDetail
            _ = self.model.isLoadingTopicFeed
            _ = self.model.topicFeedHasMore
            _ = self.model.topicFeedLoaded
            _ = self.model.topicFeedError
            _ = self.model.activeTopic
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        applyHeader()
        applyHeading()
        applyError()
        applyContent()
        applyFooter()
    }

    // MARK: 头卡

    private var headerDescription: String? {
        let text = model.topicDetail?.description ?? topic.description
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return text
    }

    private var headerColor: UIColor {
        guard let raw = model.topicDetail?.backColor else { return AppThemeUI.brand }
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let hex = UInt32(value, radix: 16) else { return AppThemeUI.brand }
        return UIColor(hex: hex)
    }

    private func applyHeader() {
        let name = model.topicDetail?.name ?? topic.name
        let description = headerDescription
        let discuss = model.topicDetail?.discuss ?? topic.discuss
        let viewCount = model.topicDetail?.view ?? topic.view
        let dynamics = model.topicDetail?.dynamics
        let backRaw = model.topicDetail?.backColor ?? ""
        let busy = model.isLoadingTopicFeed || model.isLoadingTopicDetail
        let detailLoading = model.isLoadingTopicDetail
        let signature = [
            name,
            description ?? "",
            "\(discuss ?? 0)",
            "\(viewCount ?? 0)",
            "\(dynamics ?? 0)",
            backRaw,
            busy ? "busy" : "idle",
            detailLoading ? "loading" : "loaded",
        ].joined(separator: "|")
        guard signature != headerSignature else { return }
        headerSignature = signature

        headerHost.subviews.forEach { $0.removeFromSuperview() }
        let card = TopicHeaderCardView(
            name: name,
            description: description,
            discuss: discuss,
            view: viewCount,
            dynamics: dynamics,
            backColor: headerColor,
            isDetailLoading: detailLoading,
            isRefreshDisabled: busy,
            onRefresh: { [weak self] in
                Task { await self?.model.refreshTopic() }
            }
        )
        headerHost.addFilling(card)
    }

    private func applyHeading() {
        let count = model.topicDetail?.dynamics ?? 0
        let signature = "\(count)"
        guard signature != headingSignature else { return }
        headingSignature = signature
        if count > 0 {
            headingCountLabel.text = MobileFormat.count(count)
            headingCountLabel.isHidden = false
        } else {
            headingCountLabel.isHidden = true
        }
    }

    private func applyError() {
        let error = model.topicFeedError
        let signature = error ?? ""
        guard signature != errorSignature else { return }
        errorSignature = signature

        errorHost.subviews.forEach { $0.removeFromSuperview() }
        guard let error else {
            errorHost.isHidden = true
            return
        }
        errorHost.isHidden = false
        let banner = ErrorBannerView(text: error) { [weak self] in
            Task { await self?.model.loadTopicFeed(reset: true) }
        }
        errorHost.addFilling(banner)
    }

    // MARK: 动态流

    private func applyContent() {
        let cards = model.topicFeedCards
        let cardKey = cards.map {
            "\($0.id)#\($0.likeCount)#\($0.isLiked)#\($0.commentCount)#\($0.forwardCount)#\($0.text.count)"
        }.joined(separator: ",")
        let signature = "\(model.topicFeedLoaded)|\(model.topicFeedError == nil ? "ok" : "err")|\(cards.count)|\(cardKey)"
        guard signature != contentSignature else { return }
        contentSignature = signature

        contentHost.subviews.forEach { $0.removeFromSuperview() }
        footer = nil

        if !model.topicFeedLoaded && cards.isEmpty {
            contentHost.addFilling(TopicCenteredSpinnerView(topPadding: 50))
            return
        }
        if cards.isEmpty {
            if model.topicFeedError == nil {
                let empty = EmptyStateView(
                    icon: "text.bubble",
                    title: "暂无动态",
                    message: "这个话题下还没有内容",
                    iconSize: 32,
                    verticalPadding: 80
                )
                contentHost.addFilling(empty)
            }
            return
        }

        let cardsStack = UIStackView()
        cardsStack.axis = .vertical
        cardsStack.alignment = .fill
        cardsStack.spacing = 12
        for card in cards {
            cardsStack.addArrangedSubview(makeCardView(card))
        }
        let foot = InfiniteFooterView { [weak self] in
            self?.loadMore()
        }
        footer = foot
        cardsStack.addArrangedSubview(foot)
        contentHost.addFilling(cardsStack)
    }

    private func makeCardView(_ card: DynamicCard) -> UIView {
        TopicDynamicCardView(
            card: card,
            onOpen: { [weak self] in
                self?.push(MobileDynamicDetailViewController(card: card))
            },
            onOpenUP: { [weak self] author in
                guard let mid = author.mid else { return }
                self?.push(MobileUpSpaceViewController(route: MobileUPRoute(
                    mid: mid,
                    name: author.name,
                    avatarURL: author.avatarURL
                )))
            },
            onOpenPGC: { [weak self] seasonID in
                self?.push(MobileAnimeSeasonViewController(seasonID: seasonID))
            },
            onOpenLive: { [weak self] live in
                let room = LiveRoom(
                    roomID: live.roomID,
                    coverURL: live.coverURL,
                    title: live.title,
                    areaName: live.areaName
                )
                self?.push(MobileLiveRoomViewController(room: room))
            },
            onOpenVideo: { [weak self] video in
                guard let self else { return }
                self.model.prefetchPlayback(video)
                MobileUIShell.shared.presentPlayer(video)
            },
            onComment: { [weak self] in
                self?.push(MobileDynamicDetailViewController(card: card))
            },
            onLike: { [weak self] in
                Task { await self?.model.toggleDynamicLike(card) }
            },
            onShare: { [weak self] url in
                let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                self?.present(sheet, animated: true)
            }
        )
    }

    private func applyFooter() {
        footer?.update(
            isLoading: model.isLoadingTopicFeed,
            hasMore: model.topicFeedHasMore,
            failed: model.topicFeedError != nil,
            endText: "没有更多动态了"
        )
    }

    private func loadMore() {
        guard let footer else { return }
        footer.update(
            isLoading: true,
            hasMore: model.topicFeedHasMore,
            failed: false,
            endText: "没有更多动态了"
        )
        Task { [weak self] in
            await self?.model.loadMoreTopicFeed()
            self?.applyModel()
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.contentSize.height > 0 else { return }
        let remaining = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if remaining < 240 {
            footer?.triggerIfNeeded()
        }
    }

    // MARK: 交互

    @objc private func handleRefresh(_ sender: UIRefreshControl) {
        Task { [weak self, weak sender] in
            await self?.model.refreshTopic()
            sender?.endRefreshing()
        }
    }

    private func push(_ viewController: UIViewController) {
        navigationController?.pushViewController(viewController, animated: true)
    }
}
