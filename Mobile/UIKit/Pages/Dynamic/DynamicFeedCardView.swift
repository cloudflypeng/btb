import UIKit

// MARK: - 媒体区点击仲裁（单击 0 延迟、双击由窗口层识别器叠加）

/// 与 `MobileGestureArbitration` 一致的语义：单击在 `touchesEnded` 立即响应；
/// 随后把本次单击登记给 `MobileDoubleTapCoordinator`，窗口层双击识别器命中即叠加双击反馈。
final class DynamicArbitrationControl: DynamicHitControl {
    var onDoubleTap: (() -> Void)?
    var doubleTapID: String = ""

    private var startPoint: CGPoint = .zero
    private var didMove = false

    init() {
        super.init(pressScale: nil, haptic: false, onTap: nil)
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        startPoint = touches.first?.location(in: self) ?? .zero
        didMove = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        if hypot(point.x - startPoint.x, point.y - startPoint.y) > 10 {
            didMove = true
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !didMove else { return }
        onTap?()
        guard !doubleTapID.isEmpty,
              let touch = touches.first,
              let window else { return }
        MobileDoubleTapCoordinator.shared.registerSingleTap(
            id: doubleTapID,
            point: touch.location(in: self),
            screenPoint: touch.location(in: window),
            action: onDoubleTap
        )
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        didMove = true
    }
}

// MARK: - 正文：最多 3 行 + 下方「展开全文 / 收起」（品牌粉 14）

/// 动态正文（图文动态）：15 Regular，最多 3 行；超过时下方给「展开全文」（品牌粉 14）。
final class DynamicExpandableBodyView: UIView {
    private let text: String
    private let onTap: (() -> Void)?
    private let label = UILabel()
    private let toggleControl = FeedTapControl()
    private let toggleLabel = UILabel()
    private let stack = UIStackView()

    private var expanded = false
    private var isLong = false
    private var lastWidth: CGFloat = 0

    private static let measureFont = AppleUI.font(AppleUI.Typeface.body)
    private static let maxLines = 3

    init(text: String, onTap: (() -> Void)? = nil) {
        self.text = text
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = Self.measureFont
        label.textColor = AppleUI.Role.textPrimary
        label.numberOfLines = Self.maxLines
        label.lineBreakMode = .byTruncatingTail
        label.text = text
        label.isUserInteractionEnabled = true
        label.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleBodyTap)))
        label.accessibilityLabel = text

        toggleLabel.translatesAutoresizingMaskIntoConstraints = false
        toggleLabel.text = "展开全文"
        toggleLabel.font = AppleUI.font(size: 14, weight: .regular, textStyle: .subheadline)
        toggleLabel.textColor = AppleUI.Role.brand
        toggleLabel.isUserInteractionEnabled = false
        toggleControl.addSubview(toggleLabel)
        NSLayoutConstraint.activate([
            toggleLabel.leadingAnchor.constraint(equalTo: toggleControl.leadingAnchor),
            toggleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggleControl.trailingAnchor),
            toggleLabel.centerYAnchor.constraint(equalTo: toggleControl.centerYAnchor),
            toggleControl.heightAnchor.constraint(equalToConstant: 32),
        ])
        toggleControl.onTap = { [weak self] in self?.toggle() }
        toggleControl.isHidden = true
        toggleControl.isAccessibilityElement = true
        toggleControl.accessibilityLabel = "展开全文"
        toggleControl.accessibilityTraits = .button

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(toggleControl)
        addSubview(stack)
        addFilling(stack)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 1, abs(width - lastWidth) > 0.5 else { return }
        lastWidth = width
        applyState()
    }

    @objc private func handleBodyTap() {
        if isLong {
            toggle()
        } else {
            onTap?()
        }
    }

    private func toggle() {
        guard isLong else { return }
        expanded.toggle()
        applyState()
        MobileHaptics.light()
        animateLayout()
    }

    private func applyState() {
        isLong = Self.isLongBody(text, width: max(lastWidth, bounds.width))
        label.numberOfLines = expanded ? 0 : Self.maxLines
        toggleControl.isHidden = !isLong
        toggleLabel.text = expanded ? "收起" : "展开全文"
        toggleControl.accessibilityLabel = expanded ? "收起" : "展开全文"
        label.accessibilityLabel = text
        label.accessibilityHint = isLong ? (expanded ? "双击收起" : "双击展开全文") : ""
    }

    private func animateLayout() {
        setNeedsLayout()
        var ancestor = superview
        var target: UIView = self
        while let view = ancestor, !(view is UIScrollView) {
            view.setNeedsLayout()
            target = view
            ancestor = view.superview
        }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
            target.layoutIfNeeded()
        }
    }

    // MARK: 测量

    private static func bodyLimitHeight() -> CGFloat {
        ceil(measureFont.lineHeight * CGFloat(maxLines))
    }

    private static func textHeight(_ string: String, width: CGFloat) -> CGFloat {
        let attr = NSAttributedString(string: string, attributes: [.font: measureFont])
        let rect = attr.boundingRect(
            with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(rect.height)
    }

    private static func isLongBody(_ text: String, width: CGFloat) -> Bool {
        textHeight(text, width: width) > bodyLimitHeight() + 1
    }
}

// MARK: - 动态卡（视频动态与图文动态共用一张卡）

/// 规格 3.3：上内边 16 / 下内边 18 + 底部 1pt 发丝线（通栏）；
/// 头行（36 头像 + 昵称 15 Semibold + 13 灰时间 + 右侧 ellipsis 16 三级色）
/// → 视频动态标题 17 Semibold / 图文正文 15 Regular（3 行 + 展开全文）
/// → 16:9 封面（圆角 12 + 右下时长角标）或图片网格（3 列、间距 4、圆角 8、1:1）
/// → 行动行（转发 / 评论 / 赞，图标 16、间距 22；只有赞带数字）。
final class DynamicFeedCardView: UIView {
    private let card: DynamicCard
    private let onOpenVideo: (DynamicVideoAttachment) -> Void
    private let onOpenUP: (DynamicAuthor) -> Void
    private let onOpenCard: () -> Void
    private let onHide: () -> Void
    private let onRefresh: () -> Void

    private let heartView = LikeHeartView()
    private let likeButton: FeedIconButton

    private var liked = false
    private var likeCount: Int?

    init(
        card: DynamicCard,
        onOpenVideo: @escaping (DynamicVideoAttachment) -> Void,
        onOpenUP: @escaping (DynamicAuthor) -> Void,
        onOpenCard: @escaping () -> Void,
        onHide: @escaping () -> Void,
        onRefresh: @escaping () -> Void
    ) {
        self.card = card
        self.onOpenVideo = onOpenVideo
        self.onOpenUP = onOpenUP
        self.onOpenCard = onOpenCard
        self.onHide = onHide
        self.onRefresh = onRefresh
        likeButton = FeedIconButton(symbol: "heart", tint: AppleUI.Role.textSecondary)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.background

        let hairline = FeedHairlineView()
        addSubview(hairline)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            hairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            hairline.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            stack.bottomAnchor.constraint(equalTo: hairline.topAnchor, constant: -18),
        ])

        stack.addArrangedSubview(makeHeader())

        let title = Self.cardTitle(card)
        if !title.isEmpty {
            stack.setCustomSpacing(12, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(makeTitle(title))
        }
        let body = Self.cardBody(card)
        if !body.isEmpty {
            stack.setCustomSpacing(12, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(makeBody(body))
        }
        if let media = makeMedia() {
            stack.setCustomSpacing(12, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(media)
        }
        stack.setCustomSpacing(8, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(makeActionRow())

        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 文案（与 SwiftUI 源一致）

    private static func cardTitle(_ card: DynamicCard) -> String {
        if let video = card.attachment.video {
            let archiveTitle = video.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = video.desc.trimmingCharacters(in: .whitespacesAndNewlines)
            return archiveTitle == body ? "" : archiveTitle
        }
        return card.opusTitle
    }

    private static func cardBody(_ card: DynamicCard) -> String {
        if let video = card.attachment.video {
            return video.desc.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let summary = card.opusSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !summary.isEmpty { return summary }
        if cardTitle(card).isEmpty { return card.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        return ""
    }

    // MARK: 头行

    private func makeHeader() -> UIView {
        var metaParts: [String] = []
        let actionText = card.author.pubAction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !actionText.isEmpty { metaParts.append(actionText) }
        let timeText = MobileFormatCache.relativeTime(card.author.pubTs)
        if !timeText.isEmpty { metaParts.append(timeText) }

        let refresh = UIAction(title: "刷新", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
            self?.onRefresh()
        }
        let hide = UIAction(
            title: "不感兴趣",
            image: UIImage(systemName: "eye.slash"),
            attributes: .destructive
        ) { [weak self] _ in
            self?.onHide()
        }

        return FeedAuthorHeaderView(
            avatarURL: card.author.avatarURL,
            name: card.author.name,
            metaText: metaParts.joined(separator: " · "),
            trailing: FeedEllipsisButton(menu: UIMenu(children: [refresh, hide])),
            onTapAuthor: { [weak self] in
                guard let self else { return }
                self.onOpenUP(self.card.author)
            }
        )
    }

    // MARK: 标题 / 正文

    private func makeTitle(_ title: String) -> UIView {
        let control = FeedTapControl(onTap: { [weak self] in self?.onOpenCard() })
        control.isAccessibilityElement = true
        control.accessibilityLabel = title
        control.accessibilityTraits = .button
        let label = UILabel(
            text: title,
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary,
            lines: 2
        )
        label.lineBreakMode = .byTruncatingTail
        label.isUserInteractionEnabled = false
        control.addFilling(label)
        return control
    }

    private func makeBody(_ body: String) -> UIView {
        DynamicExpandableBodyView(text: body, onTap: { [weak self] in self?.onOpenCard() })
    }

    // MARK: 媒体

    private func makeMedia() -> UIView? {
        let video = card.attachment.video
        let pictures = card.attachment.pictures
        guard video != nil || !pictures.isEmpty else { return nil }

        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false

        let content: UIView
        if let video {
            content = FeedCoverView(url: video.coverURL, durationText: video.durationText)
        } else {
            content = DynamicImageGridView(pictures: pictures)
        }

        let arbitration = DynamicArbitrationControl()
        arbitration.doubleTapID = card.id
        if let video {
            arbitration.accessibilityLabel = Self.coverAccessibility(video)
            arbitration.onTap = { [weak self] in
                self?.onOpenVideo(video)
            }
        } else {
            arbitration.accessibilityLabel = "动态图片"
            arbitration.onTap = { [weak self] in
                self?.onOpenCard()
            }
        }
        arbitration.onDoubleTap = { [weak self] in
            self?.performLike()
        }
        let tappable = content.feedTappable(arbitration)

        wrapper.addFilling(tappable)
        wrapper.addSubview(heartView)
        NSLayoutConstraint.activate([
            heartView.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            heartView.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
        ])
        return wrapper
    }

    private static func coverAccessibility(_ video: DynamicVideoAttachment) -> String {
        var parts = [video.title]
        let play = MobileFormat.compactNumeric(video.playText)
        if !play.isEmpty { parts.append(play + "播放") }
        return parts.filter { !$0.isEmpty }.joined(separator: "，")
    }

    // MARK: 行动行（图标 16、间距 22；转发 / 评论不带数字，赞带数字）

    private func makeActionRow() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 22
        row.translatesAutoresizingMaskIntoConstraints = false

        let openAction: () -> Void = { [weak self] in
            guard let self else { return }
            if let video = self.card.attachment.video {
                self.onOpenVideo(video)
            } else {
                self.onOpenCard()
            }
        }

        let forward = FeedIconButton(
            symbol: "arrow.up.right",
            tint: AppleUI.Role.textSecondary,
            onTap: openAction
        )
        forward.accessibilityLabel = card.forwardCount > 0 ? "转发 \(card.forwardCount)" : "转发"
        row.addArrangedSubview(forward)

        let comment = FeedIconButton(
            symbol: "message",
            tint: AppleUI.Role.textSecondary,
            onTap: openAction
        )
        comment.accessibilityLabel = "评论 \(card.commentCount)"
        row.addArrangedSubview(comment)

        likeButton.onTap = { [weak self] in self?.performLike() }
        likeButton.setText(MobileFormat.count(likeCount ?? card.likeCount))
        likeButton.accessibilityLabel = "赞 \(card.likeCount)"
        row.addArrangedSubview(likeButton)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addFilling(row)
        return wrapper
    }

    // MARK: 双击 / 点赞（卡内局部状态）

    private func performLike() {
        guard !liked else { return }
        liked = true
        let next = (likeCount ?? card.likeCount) + 1
        likeCount = next
        likeButton.setSymbol("heart.fill")
        likeButton.setText(MobileFormat.count(next))
        likeButton.setTint(AppleUI.Role.brand)
        likeButton.accessibilityLabel = "已赞"
        heartView.pop()
        MobileHaptics.medium()
    }
}

// MARK: - 长按系统上下文菜单

extension DynamicFeedCardView: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            let copy = UIAction(title: "复制链接", image: UIImage(systemName: "link")) { _ in
                UIPasteboard.general.string = "https://www.bilibili.com/opus/\(self.card.id)"
                MobileUIShell.shared.model.showToast("链接已复制")
            }
            let refresh = UIAction(title: "刷新", image: UIImage(systemName: "arrow.clockwise")) { _ in
                self.onRefresh()
            }
            let hide = UIAction(
                title: "不感兴趣",
                image: UIImage(systemName: "eye.slash"),
                attributes: .destructive
            ) { _ in
                self.onHide()
            }
            return UIMenu(children: [copy, refresh, hide])
        }
    }
}
