import UIKit

/// 动态详情页（UIKit 版）：系统导航栏（标题「动态」inline）+ 详情卡 + 评论列表
/// + 底部评论输入条；图片查看器全屏弹出，UP / 番剧 / 直播走推入页。
final class MobileDynamicDetailViewController: UIViewController, UIScrollViewDelegate, UITextViewDelegate {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }
    private let initialCard: DynamicCard
    private var liveCard: DynamicCard {
        if let active = model.activeDynamic, active.id == initialCard.id { return active }
        return model.dynamicCards.first { $0.id == initialCard.id } ?? initialCard
    }

    // MARK: 状态

    private var lastCard: DynamicCard?
    private var commentsSignature = "\u{0}"
    private var commentsFooter: InfiniteFooterView?
    private var commentLoadInFlight = false
    /// 已展开全文的评论 id（与播放页评论区一致：正文 3 行 + 展开全文）。
    private var expandedCommentIDs = Set<Int64>()

    // MARK: 视图

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let cardHost = UIView()
    private let commentsHost = UIStackView()

    private let composer = UIView()
    private let textContainer = UIView()
    private let textView = UITextView()
    private let placeholderLabel = UILabel()
    private let sendButton = DynamicSendButton()
    private var textHeightConstraint: NSLayoutConstraint?
    private var lastTextWidth: CGFloat = 0

    init(card: DynamicCard) {
        self.initialCard = card
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background
        navigationItem.title = "动态"
        navigationItem.largeTitleDisplayMode = .never
        buildUI()
        model.openDynamic(initialCard)
        armModel()
        applyModel()
        let card = initialCard
        Task { [weak self] in
            await self?.model.loadDynamicComments(for: card, reset: true)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateComposerHeightIfNeeded()
        triggerCommentsFooterIfNeeded()
    }

    // MARK: 构建界面

    private func buildUI() {
        // 滚动内容
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.backgroundColor = .clear
        scrollView.delegate = self
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 16
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        cardHost.translatesAutoresizingMaskIntoConstraints = false
        commentsHost.axis = .vertical
        commentsHost.alignment = .fill
        commentsHost.spacing = 14
        commentsHost.translatesAutoresizingMaskIntoConstraints = false

        // 详情卡自带页边 20 + 通栏发丝线，所以卡片宿主通栏；评论区外面包一层 20 页边。
        let commentsWrapper = UIView()
        commentsWrapper.translatesAutoresizingMaskIntoConstraints = false
        commentsWrapper.addFilling(
            commentsHost,
            insets: UIEdgeInsets(top: 0, left: AppleUI.Metric.pageMargin, bottom: 0, right: AppleUI.Metric.pageMargin)
        )
        contentStack.addArrangedSubview(cardHost)
        contentStack.addArrangedSubview(commentsWrapper)

        buildComposer()
        view.addSubview(composer)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: composer.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -84),

            composer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            composer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            composer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])
    }

    private func buildComposer() {
        composer.translatesAutoresizingMaskIntoConstraints = false

        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        blur.translatesAutoresizingMaskIntoConstraints = false
        composer.addFilling(blur)

        textContainer.translatesAutoresizingMaskIntoConstraints = false
        textContainer.backgroundColor = AppleUI.Role.surface2
        textContainer.layer.cornerRadius = 18
        textContainer.layer.cornerCurve = .continuous
        textContainer.clipsToBounds = true

        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.backgroundColor = .clear
        textView.font = AppleUI.font(AppleUI.Typeface.body)
        textView.textColor = AppleUI.Role.textPrimary
        textView.tintColor = AppleUI.Role.brand
        textView.isScrollEnabled = false
        textView.isEditable = true
        textView.textContainerInset = UIEdgeInsets(top: 9, left: 14, bottom: 9, right: 14)
        textView.textContainer.lineFragmentPadding = 0
        textView.delegate = self
        textContainer.addSubview(textView)

        let height = textView.heightAnchor.constraint(equalToConstant: 36)
        textHeightConstraint = height
        NSLayoutConstraint.activate([
            height,
            textView.topAnchor.constraint(equalTo: textContainer.topAnchor),
            textView.bottomAnchor.constraint(equalTo: textContainer.bottomAnchor),
            textView.leadingAnchor.constraint(equalTo: textContainer.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: textContainer.trailingAnchor),
        ])

        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        placeholderLabel.text = "发一条友善的评论"
        placeholderLabel.font = AppleUI.font(AppleUI.Typeface.body)
        placeholderLabel.textColor = AppleUI.Role.textTertiary
        placeholderLabel.isUserInteractionEnabled = false
        textContainer.addSubview(placeholderLabel)
        NSLayoutConstraint.activate([
            placeholderLabel.leadingAnchor.constraint(equalTo: textContainer.leadingAnchor, constant: 14),
            placeholderLabel.centerYAnchor.constraint(equalTo: textContainer.centerYAnchor),
        ])

        sendButton.translatesAutoresizingMaskIntoConstraints = false
        sendButton.onTap = { [weak self] in self?.sendComment() }
        sendButton.isAccessibilityElement = true
        sendButton.accessibilityLabel = "发送"
        sendButton.accessibilityTraits = .button

        textContainer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textContainer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [textContainer, sendButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        blur.contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: blur.contentView.topAnchor, constant: 8),
            row.bottomAnchor.constraint(equalTo: blur.contentView.bottomAnchor, constant: -8),
            row.leadingAnchor.constraint(equalTo: blur.contentView.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            row.trailingAnchor.constraint(equalTo: blur.contentView.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
        ])
        updateSendState()
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.activeDynamic
            _ = self.model.dynamicCards
            _ = self.model.dynamicComments
            _ = self.model.dynamicCommentTotal
            _ = self.model.isLoadingDynamicComments
            _ = self.model.isPostingDynamicComment
            _ = self.model.dynamicCommentsError
            _ = self.model.hasAccount
            _ = self.model.activeAccount?.mid
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let card = liveCard
        if card != lastCard {
            lastCard = card
            rebuildCard(card)
        }

        let comments = model.dynamicComments
        let sig = [
            card.id,
            "\(card.commentType)",
            "\(model.dynamicCommentTotal)",
            "\(model.isLoadingDynamicComments)",
            "\(model.hasAccount)",
            model.dynamicCommentsError ?? "",
            comments.map { "\($0.id)#\($0.likeCount)#\($0.isLiked)#\($0.replies.count)" }.joined(separator: ","),
        ].joined(separator: "|")
        if sig != commentsSignature {
            commentsSignature = sig
            rebuildComments(card: card)
        }

        sendButton.setPosting(model.isPostingDynamicComment)
        updateSendState()
        view.setNeedsLayout()
    }

    // MARK: 详情卡

    private func rebuildCard(_ card: DynamicCard) {
        cardHost.subviews.forEach { $0.removeFromSuperview() }
        let cardView = DynamicDetailCardView(
            card: card,
            onComment: { [weak self] in self?.scrollToComments() },
            onOpenUP: { [weak self] author in self?.openUP(author) },
            onOpenPGC: { [weak self] seasonID in self?.openAnime(seasonID: seasonID) },
            onOpenLive: { [weak self] live in self?.openLive(live) },
            onOpenImage: { [weak self] pictures, index in self?.openImages(pictures, index: index) },
            onOpenVideo: { [weak self] video, author in self?.openVideo(video, author: author) },
            onShare: { [weak self] url in self?.share(url) }
        )
        cardHost.addFilling(cardView)
    }

    // MARK: 评论区

    private func rebuildComments(card: DynamicCard) {
        commentsHost.arrangedSubviews.forEach {
            commentsHost.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        commentsFooter = nil

        let header = UIStackView()
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 6
        header.translatesAutoresizingMaskIntoConstraints = false
        let title = UILabel(
            text: "评论",
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary
        )
        header.addArrangedSubview(title)
        if model.dynamicCommentTotal > 0 {
            header.addArrangedSubview(UILabel(
                text: MobileFormat.count(model.dynamicCommentTotal),
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textSecondary
            ))
        }
        let headerSpacer = UIView()
        headerSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        header.addArrangedSubview(headerSpacer)
        commentsHost.addArrangedSubview(header)

        if card.commentType <= 0 {
            commentsHost.addArrangedSubview(UILabel(
                text: "该动态暂不支持评论",
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textTertiary
            ))
            return
        }

        if model.isLoadingDynamicComments && model.dynamicComments.isEmpty {
            let host = UIView()
            host.translatesAutoresizingMaskIntoConstraints = false
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.startAnimating()
            host.addSubview(spinner)
            NSLayoutConstraint.activate([
                host.heightAnchor.constraint(equalToConstant: 52),
                spinner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                spinner.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            ])
            commentsHost.addArrangedSubview(host)
            return
        }

        if model.dynamicComments.isEmpty {
            let text = model.dynamicCommentsError ?? (model.hasAccount ? "还没有评论" : "登录后查看评论")
            let label = UILabel(
                text: text,
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textTertiary,
                lines: 0,
                alignment: .center
            )
            let wrapper = UIView()
            wrapper.translatesAutoresizingMaskIntoConstraints = false
            wrapper.addFilling(label, insets: UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0))
            commentsHost.addArrangedSubview(wrapper)
            return
        }

        let list = UIStackView()
        list.axis = .vertical
        list.alignment = .fill
        list.spacing = 16
        list.translatesAutoresizingMaskIntoConstraints = false
        for comment in model.dynamicComments {
            list.addArrangedSubview(makeCommentRow(comment, card: card))
        }
        if model.dynamicComments.count < model.dynamicCommentTotal {
            let footer = InfiniteFooterView(onLoadMore: { [weak self] in self?.loadMoreComments() })
            footer.update(
                isLoading: model.isLoadingDynamicComments,
                hasMore: true,
                failed: model.dynamicCommentsError != nil
            )
            list.addArrangedSubview(footer)
            commentsFooter = footer
        }
        commentsHost.addArrangedSubview(list)
    }

    /// 评论行：直接复用播放页已重做的 `PlayerCommentRowView`（头像 36 / 昵称 15 Semibold /
    /// 正文 3 行 + 展开全文 / 楼中楼预览 / 回复 · ⋯），两处评论区保持同一套卡片语言。
    private func makeCommentRow(_ comment: VideoComment, card: DynamicCard) -> UIView {
        let row = PlayerCommentRowView(
            comment: comment,
            isEnabled: true,
            isExpanded: expandedCommentIDs.contains(comment.id)
        )
        row.onLike = { [weak self] in
            guard let self else { return }
            Task { await self.model.toggleDynamicCommentLike(comment, card: card) }
        }
        row.onToggleExpand = { [weak self] in
            guard let self else { return }
            if self.expandedCommentIDs.contains(comment.id) {
                self.expandedCommentIDs.remove(comment.id)
            } else {
                self.expandedCommentIDs.insert(comment.id)
            }
            self.commentsSignature = "\u{0}"
            self.applyModel()
        }
        row.onReply = { [weak self] in
            self?.textView.becomeFirstResponder()
        }
        row.onCopy = { [weak self] in
            UIPasteboard.general.string = comment.message
            self?.model.showToast("评论已复制")
        }
        row.onReport = { [weak self] reason in
            guard let self else { return }
            Task { await self.model.reportComment(comment, reason: reason) }
        }
        return row
    }

    private func loadMoreComments() {
        guard !commentLoadInFlight else { return }
        commentLoadInFlight = true
        let card = liveCard
        Task { [weak self] in
            guard let self else { return }
            await self.model.loadDynamicComments(for: card)
            self.commentLoadInFlight = false
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === self.scrollView else { return }
        triggerCommentsFooterIfNeeded()
    }

    private func triggerCommentsFooterIfNeeded() {
        guard let footer = commentsFooter, footer.window != nil else { return }
        let rect = footer.convert(footer.bounds, to: scrollView)
        let visibleTop = scrollView.contentOffset.y
        let visibleBottom = visibleTop + scrollView.bounds.height
        if rect.minY < visibleBottom && rect.maxY > visibleTop {
            footer.triggerIfNeeded()
        }
    }

    private func scrollToComments() {
        view.layoutIfNeeded()
        let rect = commentsHost.convert(commentsHost.bounds, to: scrollView)
        let maxY = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
        let y = min(max(rect.minY - 8, 0), maxY)
        UIView.animate(withDuration: 0.25) {
            self.scrollView.contentOffset = CGPoint(x: 0, y: y)
        }
    }

    // MARK: 输入条

    func textViewDidChange(_ textView: UITextView) {
        updateComposerHeightIfNeeded(force: true)
        updateSendState()
    }

    private func updateSendState() {
        placeholderLabel.isHidden = !textView.text.isEmpty
        let trimmed = textView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        sendButton.isEnabled = !trimmed.isEmpty && !model.isPostingDynamicComment
    }

    private func updateComposerHeightIfNeeded(force: Bool = false) {
        let width = textView.bounds.width > 0 ? textView.bounds.width : max(view.bounds.width - AppleUI.Metric.pageMargin * 2 - 10 - 56, 120)
        guard force || abs(width - lastTextWidth) > 0.5 else { return }
        lastTextWidth = width
        let fitting = textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let maxHeight = ceil((textView.font ?? AppleUI.font(AppleUI.Typeface.body)).lineHeight * 3 + 18)
        let clamped = min(max(fitting, 36), maxHeight)
        textHeightConstraint?.constant = clamped
        textView.isScrollEnabled = fitting > maxHeight
    }

    private func sendComment() {
        let text = textView.text ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !model.isPostingDynamicComment else { return }
        let card = liveCard
        textView.text = ""
        textView.resignFirstResponder()
        updateComposerHeightIfNeeded(force: true)
        updateSendState()
        Task { [weak self] in
            _ = await self?.model.postDynamicComment(text, card: card)
        }
    }

    // MARK: 导航 / 播放 / 分享

    private func openUP(_ author: DynamicAuthor) {
        guard let mid = author.mid else { return }
        let route = MobileUPRoute(mid: mid, name: author.name, avatarURL: author.avatarURL)
        navigationController?.pushViewController(MobileUpSpaceViewController(route: route), animated: true)
    }

    private func openAnime(seasonID: Int64) {
        navigationController?.pushViewController(MobileAnimeSeasonViewController(seasonID: seasonID), animated: true)
    }

    private func openLive(_ live: DynamicLiveAttachment) {
        let room = LiveRoom(
            roomID: live.roomID,
            coverURL: live.coverURL,
            title: live.title,
            areaName: live.areaName
        )
        navigationController?.pushViewController(MobileLiveRoomViewController(room: room), animated: true)
    }

    private func openImages(_ pictures: [DynamicPicture], index: Int) {
        let viewer = DynamicImageViewerController(pictures: pictures, index: index)
        present(viewer, animated: true)
    }

    private func openVideo(_ video: DynamicVideoAttachment, author: DynamicAuthor) {
        let item = VideoItem(
            dynamicVideo: video,
            ownerName: author.name,
            ownerFaceURL: author.avatarURL,
            ownerMid: author.mid
        )
        model.prefetchPlayback(item)
        shell.presentPlayer(item)
    }

    private func share(_ url: URL) {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        present(activity, animated: true)
    }
}

// MARK: - 发送按钮

/// 发送胶囊：34 高、品牌红底、白字 13 semibold（发送中变 34×34 转圈）。
final class DynamicSendButton: UIControl {
    var onTap: (() -> Void)?

    private let label = UILabel(
        text: "发送",
        font: AppleUI.semanticFont(.subheadline, weight: .semibold),
        color: AppleUI.Role.onBrand,
        alignment: .center
    )
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var widthConstraint: NSLayoutConstraint?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.brand
        layer.cornerRadius = 17
        layer.cornerCurve = .continuous
        clipsToBounds = true

        label.translatesAutoresizingMaskIntoConstraints = false
        label.isUserInteractionEnabled = false
        addSubview(label)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = AppleUI.Role.onBrand
        spinner.hidesWhenStopped = true
        spinner.isUserInteractionEnabled = false
        addSubview(spinner)
        let width = widthAnchor.constraint(equalToConstant: 56)
        widthConstraint = width
        NSLayoutConstraint.activate([
            width,
            heightAnchor.constraint(equalToConstant: 34),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTap() {
        guard isEnabled else { return }
        onTap?()
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.45 }
    }

    func setPosting(_ posting: Bool) {
        label.isHidden = posting
        widthConstraint?.constant = posting ? 34 : 56
        if posting {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
        accessibilityLabel = posting ? "发送中" : "发送"
    }
}
