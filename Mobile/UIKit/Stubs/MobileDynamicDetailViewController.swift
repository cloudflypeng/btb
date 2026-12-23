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
        view.backgroundColor = AppThemeUI.background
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

        contentStack.addArrangedSubview(cardHost)
        contentStack.addArrangedSubview(commentsHost)

        buildComposer()
        view.addSubview(composer)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: composer.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -14),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -28),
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
        textContainer.backgroundColor = AppThemeUI.chip
        textContainer.layer.cornerRadius = 18
        textContainer.layer.cornerCurve = .continuous
        textContainer.clipsToBounds = true

        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.backgroundColor = .clear
        textView.font = .systemFont(ofSize: 13.5)
        textView.textColor = AppThemeUI.text
        textView.tintColor = AppThemeUI.brand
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
        placeholderLabel.font = .systemFont(ofSize: 13.5)
        placeholderLabel.textColor = AppThemeUI.placeholder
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
            row.leadingAnchor.constraint(equalTo: blur.contentView.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: blur.contentView.trailingAnchor, constant: -14),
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
        let title = UILabel(text: "评论", font: .systemFont(ofSize: 17, weight: .bold), color: AppThemeUI.text)
        header.addArrangedSubview(title)
        if model.dynamicCommentTotal > 0 {
            header.addArrangedSubview(UILabel(
                text: MobileFormat.count(model.dynamicCommentTotal),
                font: .systemFont(ofSize: 12),
                color: AppThemeUI.secondary
            ))
        }
        let headerSpacer = UIView()
        headerSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        header.addArrangedSubview(headerSpacer)
        commentsHost.addArrangedSubview(header)

        if card.commentType <= 0 {
            commentsHost.addArrangedSubview(UILabel(
                text: "该动态暂不支持评论",
                font: .systemFont(ofSize: 13),
                color: AppThemeUI.tertiary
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
                font: .systemFont(ofSize: 13),
                color: AppThemeUI.tertiary,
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

    private func makeCommentRow(_ comment: VideoComment, card: DynamicCard) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: comment.avatarURL, size: 30)
        avatar.setContentHuggingPriority(.required, for: .horizontal)
        avatar.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.addArrangedSubview(avatar)

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .fill
        info.spacing = 5
        info.translatesAutoresizingMaskIntoConstraints = false
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let head = UIStackView()
        head.axis = .horizontal
        head.alignment = .center
        head.spacing = 6
        head.translatesAutoresizingMaskIntoConstraints = false
        head.addArrangedSubview(UILabel(text: comment.author, font: .systemFont(ofSize: 12, weight: .medium), color: AppThemeUI.secondary))
        if !comment.timeText.isEmpty {
            head.addArrangedSubview(UILabel(text: comment.timeText, font: .systemFont(ofSize: 10.5), color: AppThemeUI.tertiary))
        }
        let headSpacer = UIView()
        headSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        head.addArrangedSubview(headSpacer)

        let likeColor = comment.isLiked ? AppThemeUI.brand : AppThemeUI.tertiary
        let likeControl = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self else { return }
            Task { await self.model.toggleDynamicCommentLike(comment, card: card) }
        })
        let heart = UIImageView(image: UIImage(
            systemName: comment.isLiked ? "heart.fill" : "heart",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .regular)
        ))
        heart.tintColor = likeColor
        heart.contentMode = .scaleAspectFit
        heart.translatesAutoresizingMaskIntoConstraints = false
        heart.isUserInteractionEnabled = false
        let likeStack = UIStackView(arrangedSubviews: [heart])
        likeStack.axis = .horizontal
        likeStack.alignment = .center
        likeStack.spacing = 3
        likeStack.isUserInteractionEnabled = false
        if comment.likeCount > 0 {
            let countLabel = UILabel(text: MobileFormat.count(comment.likeCount), font: .systemFont(ofSize: 11), color: likeColor)
            countLabel.isUserInteractionEnabled = false
            likeStack.addArrangedSubview(countLabel)
        }
        likeControl.addFilling(likeStack)
        likeControl.isAccessibilityElement = true
        likeControl.accessibilityLabel = comment.isLiked ? "已赞" : "赞"
        likeControl.accessibilityTraits = .button
        head.addArrangedSubview(likeControl)
        info.addArrangedSubview(head)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        let message = UILabel()
        message.translatesAutoresizingMaskIntoConstraints = false
        message.numberOfLines = 0
        message.lineBreakMode = .byWordWrapping
        message.textColor = AppThemeUI.text
        message.attributedText = NSAttributedString(
            string: comment.message,
            attributes: [
                .font: UIFont.systemFont(ofSize: 13.5),
                .paragraphStyle: paragraph,
            ]
        )
        info.addArrangedSubview(message)

        if !comment.replies.isEmpty {
            let box = UIView()
            box.translatesAutoresizingMaskIntoConstraints = false
            box.backgroundColor = AppThemeUI.chip
            box.layer.cornerRadius = 8
            box.layer.cornerCurve = .continuous
            let replies = UIStackView()
            replies.axis = .vertical
            replies.alignment = .fill
            replies.spacing = 4
            replies.translatesAutoresizingMaskIntoConstraints = false
            for reply in comment.replies.prefix(2) {
                let label = UILabel(
                    text: "\(reply.author)：\(reply.message)",
                    font: .systemFont(ofSize: 12.5),
                    color: AppThemeUI.secondary,
                    lines: 3
                )
                label.lineBreakMode = .byTruncatingTail
                replies.addArrangedSubview(label)
            }
            box.addFilling(replies, insets: UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8))
            info.addArrangedSubview(box)
        }

        row.addArrangedSubview(info)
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
        let width = textView.bounds.width > 0 ? textView.bounds.width : max(view.bounds.width - 28 - 10 - 56, 120)
        guard force || abs(width - lastTextWidth) > 0.5 else { return }
        lastTextWidth = width
        let fitting = textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let maxHeight = ceil((textView.font ?? .systemFont(ofSize: 13.5)).lineHeight * 3 + 18)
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

    private let label = UILabel(text: "发送", font: .systemFont(ofSize: 13, weight: .semibold), color: .white, alignment: .center)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var widthConstraint: NSLayoutConstraint?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.brand
        layer.cornerRadius = 17
        layer.cornerCurve = .continuous
        clipsToBounds = true

        label.translatesAutoresizingMaskIntoConstraints = false
        label.isUserInteractionEnabled = false
        addSubview(label)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .white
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
