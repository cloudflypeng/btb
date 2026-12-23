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

// MARK: - 正文：最多 4 行 + 内联「… 展开」/「收起」

/// `BiliDynamicCard.expandableBody` 的 UIKit 版：15/20 正文、4 行折叠、
/// 末尾接「… 展开」（粉色 accent），展开后右侧「收起」44 高。
final class DynamicExpandableBodyView: UIView {
    private let text: String
    private let accent: UIColor
    private let ink: UIColor
    private let label = UILabel()
    private let collapseControl = DynamicHitControl(pressScale: nil, haptic: false)
    private let collapseLabel = UILabel()
    private let stack = UIStackView()

    private var expanded = false
    private var isLong = false
    private var lastWidth: CGFloat = 0

    private static let measureFont = UIFont.systemFont(ofSize: 15, weight: .regular)

    init(text: String, accent: UIColor, ink: UIColor) {
        self.text = text
        self.accent = accent
        self.ink = ink
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let displayFont = AppleUI.font(AppleUI.Typeface.body)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = displayFont
        label.textColor = ink
        label.numberOfLines = 4
        label.lineBreakMode = .byTruncatingTail
        label.text = text
        label.isUserInteractionEnabled = true
        label.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap)))
        label.accessibilityLabel = text

        collapseLabel.text = "收起"
        collapseLabel.font = AppleUI.font(AppleUI.Typeface.meta)
        collapseLabel.textColor = accent
        collapseLabel.translatesAutoresizingMaskIntoConstraints = false
        collapseLabel.isUserInteractionEnabled = false
        collapseControl.addSubview(collapseLabel)
        NSLayoutConstraint.activate([
            collapseLabel.trailingAnchor.constraint(equalTo: collapseControl.trailingAnchor),
            collapseLabel.centerYAnchor.constraint(equalTo: collapseControl.centerYAnchor),
        ])
        collapseControl.onTap = { [weak self] in self?.handleTap() }
        collapseControl.heightAnchor.constraint(equalToConstant: 44).isActive = true
        collapseControl.isHidden = true
        collapseControl.isAccessibilityElement = true
        collapseControl.accessibilityLabel = "收起"
        collapseControl.accessibilityTraits = .button

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(collapseControl)
        addSubview(stack)
        addFilling(stack)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 1, abs(width - lastWidth) > 0.5 else { return }
        lastWidth = width
        applyText(width: width)
    }

    @objc private func handleTap() {
        guard isLong else { return }
        expanded.toggle()
        applyText(width: max(lastWidth, bounds.width))
        MobileHaptics.light()
        animateLayout()
        label.accessibilityHint = isLong ? (expanded ? "双击收起" : "双击展开全文") : ""
    }

    private func applyText(width: CGFloat) {
        isLong = Self.isLongBody(text, width: width)
        let displayFont = AppleUI.font(AppleUI.Typeface.body)
        label.numberOfLines = expanded ? 0 : 4
        if expanded || !isLong {
            label.attributedText = NSAttributedString(
                string: text,
                attributes: [.font: displayFont, .foregroundColor: ink]
            )
        } else {
            let prefix = Self.collapsedPrefix(text, width: width)
            let attr = NSMutableAttributedString(
                string: prefix,
                attributes: [.font: displayFont, .foregroundColor: ink]
            )
            attr.append(NSAttributedString(
                string: "… 展开",
                attributes: [.font: displayFont, .foregroundColor: accent]
            ))
            label.attributedText = attr
        }
        collapseControl.isHidden = !(expanded && isLong)
        label.accessibilityLabel = text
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

    // MARK: 测量（与 SwiftUI 源一致：15 号系统字、4 行高度）

    private static func bodyLimitHeight() -> CGFloat {
        ceil(measureFont.lineHeight * 4)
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

    private static func collapsedPrefix(_ text: String, width: CGFloat) -> String {
        let ns = text as NSString
        let suffix = "… 展开"
        let limit = bodyLimitHeight()
        var low = 0
        var high = ns.length
        while low < high {
            let mid = (low + high + 1) / 2
            let candidate = ns.substring(to: mid) + suffix
            if textHeight(candidate, width: width) <= limit {
                low = mid
            } else {
                high = mid - 1
            }
        }
        return ns.substring(to: low).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - 动态卡（`BiliDynamicCard` 的 UIKit 版）

/// 视频段 / 关注段共用的动态卡：头行（40 头像 + 17 昵称 + 12 动作 + 12 相对时间 + ⋮）
/// → 标题 17 → 可折叠正文 15 → 16:9 封面（左下时长·播放·弹幕）或图片网格
/// → 行动行（转发 / 评论 / 赞，图标 18、间距 32、无分割线）。
final class DynamicFeedCardView: UIView {
    private let card: DynamicCard
    private let onOpenVideo: (DynamicVideoAttachment) -> Void
    private let onOpenUP: (DynamicAuthor) -> Void
    private let onOpenCard: () -> Void
    private let onHide: () -> Void
    private let onRefresh: () -> Void

    private let heartView = LikeHeartView()
    private var likeIconRef: UIImageView?
    private var likeLabelRef: UILabel?
    private weak var likeControlRef: DynamicHitControl?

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
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.canvas

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        addFilling(stack)

        stack.addArrangedSubview(makeHeader())

        let title = Self.cardTitle(card)
        if !title.isEmpty {
            stack.addArrangedSubview(makeTitle(title))
        }
        let body = Self.cardBody(card)
        if !body.isEmpty {
            stack.addArrangedSubview(makeBody(body))
        }
        if let media = makeMedia(titleEmpty: title.isEmpty) {
            stack.addArrangedSubview(media)
        }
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
        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = AppleUI.Metric.Grid.md
        row.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(row)

        let avatarControl = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self else { return }
            self.onOpenUP(self.card.author)
        })
        avatarControl.isAccessibilityElement = true
        avatarControl.accessibilityLabel = card.author.name
        avatarControl.accessibilityTraits = .button

        let avatar = RemoteImageView()
        avatar.placeholderIcon = "person.crop.circle.fill"
        avatar.backgroundColor = BiliUI.skeletonFill
        avatar.layer.cornerRadius = 20
        avatar.layer.cornerCurve = .continuous
        avatar.clipsToBounds = true
        avatar.isUserInteractionEnabled = false
        avatar.setImage(url: card.author.avatarURL)
        avatarControl.addFilling(avatar)
        NSLayoutConstraint.activate([
            avatarControl.widthAnchor.constraint(equalToConstant: 40),
            avatarControl.heightAnchor.constraint(equalToConstant: 40),
        ])
        row.addArrangedSubview(avatarControl)

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = AppleUI.Metric.Grid.xs
        info.translatesAutoresizingMaskIntoConstraints = false

        let nameLabel = UILabel(text: card.author.name, font: AppleUI.font(AppleUI.Typeface.cardTitle), color: AppleUI.label)
        nameLabel.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(nameLabel)

        let actionText = card.author.pubAction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !actionText.isEmpty {
            let actionLabel = UILabel(text: actionText, font: AppleUI.font(AppleUI.Typeface.meta), color: AppleUI.label3)
            actionLabel.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(actionLabel)
        }
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(info)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 8).isActive = true
        row.addArrangedSubview(spacer)

        let timeText = MobileFormatCache.relativeTime(card.author.pubTs)
        if !timeText.isEmpty {
            let timeLabel = UILabel(text: timeText, font: AppleUI.font(AppleUI.Typeface.meta), color: AppleUI.label3)
            timeLabel.setContentHuggingPriority(.required, for: .horizontal)
            timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(timeLabel)
        }

        row.addArrangedSubview(makeMenuButton())

        NSLayoutConstraint.activate([
            wrapper.heightAnchor.constraint(equalToConstant: 61),
            row.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 17),
            row.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            row.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            row.heightAnchor.constraint(equalToConstant: 44),
        ])
        return wrapper
    }

    private func makeMenuButton() -> UIButton {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.showsMenuAsPrimaryAction = true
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
        button.menu = UIMenu(children: [refresh, hide])
        let dots = DynamicVerticalDotsView(color: AppleUI.label2)
        button.addSubview(dots)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
            button.heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
            dots.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            dots.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        button.isAccessibilityElement = true
        button.accessibilityLabel = "更多操作"
        button.accessibilityTraits = .button
        return button
    }

    // MARK: 标题 / 正文

    private func makeTitle(_ title: String) -> UIView {
        let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            self?.onOpenCard()
        })
        control.isAccessibilityElement = true
        control.accessibilityLabel = title
        control.accessibilityTraits = .button
        let label = UILabel(text: title, font: AppleUI.font(AppleUI.Typeface.cardTitle), color: AppleUI.label, lines: 2)
        label.lineBreakMode = .byTruncatingTail
        label.isUserInteractionEnabled = false
        control.addFilling(label)
        return control.dynamicPadded(UIEdgeInsets(top: AppleUI.Metric.Grid.sm, left: AppleUI.Metric.pageMargin, bottom: 0, right: AppleUI.Metric.pageMargin))
    }

    private func makeBody(_ body: String) -> UIView {
        let bodyView = DynamicExpandableBodyView(text: body, accent: AppleUI.accent, ink: AppleUI.label)
        return bodyView.dynamicPadded(UIEdgeInsets(top: AppleUI.Metric.Grid.sm, left: AppleUI.Metric.pageMargin, bottom: 0, right: AppleUI.Metric.pageMargin))
    }

    // MARK: 媒体

    private func makeMedia(titleEmpty: Bool) -> UIView? {
        let video = card.attachment.video
        let pictures = card.attachment.pictures
        guard video != nil || !pictures.isEmpty else { return nil }

        let mediaWrapper = UIView()
        mediaWrapper.translatesAutoresizingMaskIntoConstraints = false

        let content: UIView
        if let video {
            content = makeVideoContent(video)
        } else {
            content = makePictureContent(pictures)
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
        content.addFilling(arbitration)

        let topPad: CGFloat = video != nil ? 11 : (titleEmpty ? 8 : 12)
        let sidePad: CGFloat = video != nil ? 12 : (pictures.count == 1 ? 12 : 16)
        let padded = content.dynamicPadded(UIEdgeInsets(top: topPad, left: sidePad, bottom: 0, right: sidePad))
        mediaWrapper.addFilling(padded)

        mediaWrapper.addSubview(heartView)
        NSLayoutConstraint.activate([
            heartView.centerXAnchor.constraint(equalTo: mediaWrapper.centerXAnchor),
            heartView.centerYAnchor.constraint(equalTo: mediaWrapper.centerYAnchor),
        ])
        return mediaWrapper
    }

    private func makeVideoContent(_ video: DynamicVideoAttachment) -> UIView {
        let coverHost = UIView()
        coverHost.translatesAutoresizingMaskIntoConstraints = false
        coverHost.layer.cornerRadius = 6
        coverHost.layer.cornerCurve = .continuous
        coverHost.clipsToBounds = true
        coverHost.backgroundColor = BiliUI.canvasAlt

        let image = RemoteImageView()
        image.placeholderIcon = "play.rectangle"
        image.setImage(url: video.coverURL)
        image.isUserInteractionEnabled = false
        coverHost.addFilling(image)

        let gradient = DynamicGradientView(
            colors: [
                UIColor.black.withAlphaComponent(0),
                UIColor.black.withAlphaComponent(0.45),
                UIColor.black.withAlphaComponent(0.85),
            ],
            locations: [0, 0.45, 1]
        )
        coverHost.addSubview(gradient)

        let meta = UIStackView()
        meta.axis = .horizontal
        meta.alignment = .center
        meta.spacing = 8
        meta.isUserInteractionEnabled = false
        meta.translatesAutoresizingMaskIntoConstraints = false
        coverHost.addSubview(meta)

        if !video.durationText.isEmpty {
            meta.addArrangedSubview(makeCoverMetaLabel(video.durationText))
        }
        let play = MobileFormat.compactNumeric(video.playText)
        if !play.isEmpty {
            meta.addArrangedSubview(makeCoverMetaLabel("\(play)播放"))
        }
        let danmaku = MobileFormat.compactNumeric(video.danmakuText)
        if !danmaku.isEmpty {
            meta.addArrangedSubview(makeCoverMetaLabel("\(danmaku)弹幕"))
        }

        NSLayoutConstraint.activate([
            coverHost.heightAnchor.constraint(equalTo: coverHost.widthAnchor, multiplier: 9.0 / 16.0),
            gradient.leadingAnchor.constraint(equalTo: coverHost.leadingAnchor),
            gradient.trailingAnchor.constraint(equalTo: coverHost.trailingAnchor),
            gradient.bottomAnchor.constraint(equalTo: coverHost.bottomAnchor),
            gradient.heightAnchor.constraint(equalToConstant: 48),
            meta.leadingAnchor.constraint(equalTo: coverHost.leadingAnchor, constant: 10),
            meta.bottomAnchor.constraint(equalTo: coverHost.bottomAnchor, constant: -8),
            meta.trailingAnchor.constraint(lessThanOrEqualTo: coverHost.trailingAnchor, constant: -10),
        ])
        return coverHost
    }

    private func makeCoverMetaLabel(_ text: String) -> UILabel {
        let label = UILabel.bili(text, .coverMeta, color: .white)
        label.layer.shadowColor = UIColor.black.withAlphaComponent(0.4).cgColor
        label.layer.shadowOpacity = 1
        label.layer.shadowRadius = 2
        label.layer.shadowOffset = CGSize(width: 0, height: 1)
        label.layer.masksToBounds = false
        return label
    }

    private func makePictureContent(_ pictures: [DynamicPicture]) -> UIView {
        if pictures.count == 1, let picture = pictures.first {
            let host = UIView()
            host.translatesAutoresizingMaskIntoConstraints = false
            host.layer.cornerRadius = 6
            host.layer.cornerCurve = .continuous
            host.clipsToBounds = true
            host.backgroundColor = BiliUI.canvasAlt
            let image = RemoteImageView()
            image.placeholderIcon = "photo"
            image.setImage(url: picture.url)
            image.isUserInteractionEnabled = false
            host.addFilling(image)
            host.heightAnchor.constraint(equalTo: host.widthAnchor, multiplier: 9.0 / 16.0).isActive = true
            return host
        }

        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        let rows = UIStackView()
        rows.axis = .vertical
        rows.alignment = .fill
        rows.spacing = 4
        rows.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(rows)

        let pics = Array(pictures.prefix(9))
        var index = 0
        while index < pics.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .fill
            row.distribution = .fillEqually
            row.spacing = 4
            row.translatesAutoresizingMaskIntoConstraints = false
            for _ in 0..<3 {
                let cell = UIView()
                cell.translatesAutoresizingMaskIntoConstraints = false
                if index < pics.count {
                    let tile = UIView()
                    tile.translatesAutoresizingMaskIntoConstraints = false
                    tile.layer.cornerRadius = 4
                    tile.layer.cornerCurve = .continuous
                    tile.clipsToBounds = true
                    tile.backgroundColor = BiliUI.canvasAlt
                    let image = RemoteImageView()
                    image.placeholderIcon = "photo"
                    image.setImage(url: pics[index].url)
                    image.isUserInteractionEnabled = false
                    tile.addFilling(image)
                    cell.addFilling(tile)
                    index += 1
                }
                cell.heightAnchor.constraint(equalTo: cell.widthAnchor).isActive = true
                row.addArrangedSubview(cell)
            }
            rows.addArrangedSubview(row)
        }

        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: host.topAnchor),
            rows.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
        return host
    }

    private static func coverAccessibility(_ video: DynamicVideoAttachment) -> String {
        var parts = [video.title]
        let play = MobileFormat.compactNumeric(video.playText)
        if !play.isEmpty { parts.append(play + "播放") }
        return parts.filter { !$0.isEmpty }.joined(separator: "，")
    }

    // MARK: 行动行

    private func makeActionRow() -> UIView {
        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 32
        row.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(row)

        let openAction: () -> Void = { [weak self] in
            guard let self else { return }
            if let video = self.card.attachment.video {
                self.onOpenVideo(video)
            } else {
                self.onOpenCard()
            }
        }

        let forwardText = card.forwardCount > 0 ? MobileFormat.count(card.forwardCount) : "转发"
        let forward = makeActionItem(
            symbol: "arrowshape.turn.up.right",
            text: forwardText,
            color: AppleUI.label2,
            accessibility: card.forwardCount > 0 ? "转发 \(card.forwardCount)" : "转发",
            onTap: openAction
        )
        row.addArrangedSubview(forward.control)

        let commentText = MobileFormat.count(card.commentCount)
        let comment = makeActionItem(
            symbol: "bubble.left",
            text: commentText,
            color: AppleUI.label2,
            accessibility: "评论 \(card.commentCount)",
            onTap: openAction
        )
        row.addArrangedSubview(comment.control)

        let like = makeActionItem(
            symbol: liked ? "hand.thumbsup.fill" : "hand.thumbsup",
            text: MobileFormat.count(likeCount ?? card.likeCount),
            color: AppleUI.label2,
            accessibility: "赞 \(card.likeCount)",
            onTap: { [weak self] in self?.performLike() }
        )
        likeIconRef = like.icon
        likeLabelRef = like.label
        likeControlRef = like.control
        row.addArrangedSubview(like.control)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 38),
            row.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -5),
            row.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            row.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            row.heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
        ])
        return wrapper
    }

    private struct ActionItem {
        let control: DynamicHitControl
        let icon: UIImageView
        let label: UILabel
    }

    private func makeActionItem(
        symbol: String,
        text: String,
        color: UIColor,
        accessibility: String,
        onTap: @escaping () -> Void
    ) -> ActionItem {
        let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: onTap)
        let icon = UIImageView(image: UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
        ))
        icon.tintColor = color
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.isUserInteractionEnabled = false
        let label = UILabel(text: text, font: AppleUI.font(AppleUI.Typeface.body, numeric: true), color: color)
        label.isUserInteractionEnabled = false
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = AppleUI.Metric.Grid.xs
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        control.addFilling(stack)
        control.heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea).isActive = true
        control.isAccessibilityElement = true
        control.accessibilityLabel = accessibility
        control.accessibilityTraits = .button
        return ActionItem(control: control, icon: icon, label: label)
    }

    // MARK: 双击 / 点赞（卡内局部状态）

    private func performLike() {
        guard !liked else { return }
        liked = true
        let next = (likeCount ?? card.likeCount) + 1
        likeCount = next
        likeLabelRef?.text = MobileFormat.count(next)
        likeLabelRef?.textColor = AppleUI.accent
        likeIconRef?.image = UIImage(
            systemName: "hand.thumbsup.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
        )
        likeIconRef?.tintColor = AppleUI.accent
        likeControlRef?.accessibilityLabel = "已赞"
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
