import UIKit

// 播放页评论区（UIKit 版）：对应 SwiftUI 的 `MobileCommentRow` / `commentsHeader` /
// `commentInputBar` / `InfiniteScrollFooter`。
//
// 布局与文案严格照 SwiftUI 原件：横向留白 16、正文 3 行截断（超过 40 字给「展开全文」）、
// 楼中楼最多 2 条预览 + 「查看全部 N 条回复 ›」、页脚「回复 / 赞 / ⋯」、
// 底部输入栏（占位文案 / 回复目标 / 发送）。

// MARK: - 评论区按钮

/// 评论区按钮：对应 SwiftUI 的 `.plain` 按钮 —— 不走系统压暗，按下 0.85；
/// 禁用时 0.35（`dimsWhenDisabled` 为 false 的按钮保持原色，对应「查看全部回复」）。
final class PlayerCommentButton: UIControl {
    var onTap: (() -> Void)?
    /// 禁用时是否变淡。
    var dimsWhenDisabled = true

    private let stack = UIStackView()
    private let label = UILabel()
    private var imageViews: [UIImageView] = []

    init(
        leadingImage: UIImage? = nil,
        text: String? = nil,
        trailingImage: UIImage? = nil,
        font: UIFont,
        color: UIColor,
        spacing: CGFloat = 3,
        minWidth: CGFloat = 44,
        minHeight: CGFloat = 44
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = spacing
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false

        if let leadingImage {
            let image = UIImageView(image: leadingImage)
            image.contentMode = .scaleAspectFit
            image.tintColor = color
            image.setContentHuggingPriority(.required, for: .horizontal)
            imageViews.append(image)
            stack.addArrangedSubview(image)
        }
        if let text {
            label.text = text
            label.font = font
            label.textColor = color
            label.setContentHuggingPriority(.required, for: .horizontal)
            stack.addArrangedSubview(label)
        }
        if let trailingImage {
            let image = UIImageView(image: trailingImage)
            image.contentMode = .scaleAspectFit
            image.tintColor = color
            image.setContentHuggingPriority(.required, for: .horizontal)
            imageViews.append(image)
            stack.addArrangedSubview(image)
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth),
            heightAnchor.constraint(greaterThanOrEqualToConstant: minHeight),
        ])

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        addTarget(self, action: #selector(handleDown), for: .touchDown)
        addTarget(self, action: #selector(handleUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setColor(_ color: UIColor) {
        label.textColor = color
        imageViews.forEach { $0.tintColor = color }
    }

    @objc private func handleTap() {
        onTap?()
    }

    @objc private func handleDown() {
        UIView.animate(withDuration: 0.12) { self.alpha = 0.85 }
    }

    @objc private func handleUp() {
        UIView.animate(withDuration: 0.12) { self.alpha = self.isEnabled ? 1 : 0.35 }
    }

    override var isEnabled: Bool {
        didSet {
            alpha = isEnabled ? 1 : (dimsWhenDisabled ? 0.35 : 1)
            isUserInteractionEnabled = isEnabled
        }
    }
}

// MARK: - 骨架块

/// 骨架条：圆角 3 的浅灰块（对应 SwiftUI 的 `RoundedRectangle` + `skeletonFill`）。
final class PlayerSkeletonBar: UIView {
    init(width: CGFloat, height: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.skeletonFill
        layer.cornerRadius = 3
        layer.cornerCurve = .continuous
        isUserInteractionEnabled = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: height),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 评论头

/// 评论头：分区标题「评论」+ 右侧「全部 5046 ›」（系统蓝 15 + chevron.right 12）+ 排序菜单。
final class PlayerCommentsHeaderView: UIView {
    private let titleLabel = UILabel(
        text: "评论",
        font: AppleUI.Semantic.sectionTitle,
        color: AppleUI.Role.textPrimary
    )
    private let sortButton = UIButton(type: .system)
    private let allButton = UIControl()
    private let allLabel = UILabel()
    private let allChevron = UIImageView(image: UIImage(
        systemName: "chevron.right",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
    ))

    /// 「全部 N ›」：进入完整评论列表。
    var onOpenAll: (() -> Void)?

    init(total: Int?, sort: Int, onSort: @escaping (Int) -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        sortButton.translatesAutoresizingMaskIntoConstraints = false
        sortButton.setImage(
            UIImage(
                systemName: "arrow.up.arrow.down",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            ),
            for: .normal
        )
        sortButton.tintColor = AppleUI.Role.textTertiary
        sortButton.showsMenuAsPrimaryAction = true
        sortButton.accessibilityLabel = PlayerCopy.commentSortLabel
        addSubview(sortButton)

        allButton.translatesAutoresizingMaskIntoConstraints = false
        allLabel.translatesAutoresizingMaskIntoConstraints = false
        allLabel.font = AppleUI.Semantic.link
        allLabel.textColor = PlayerPalette.secondary
        allLabel.isUserInteractionEnabled = false
        allButton.addSubview(allLabel)

        allChevron.translatesAutoresizingMaskIntoConstraints = false
        allChevron.tintColor = PlayerPalette.secondary
        allChevron.contentMode = .center
        allChevron.isUserInteractionEnabled = false
        allButton.addSubview(allChevron)

        allButton.addAction(UIAction { [weak self] _ in self?.onOpenAll?() }, for: .touchUpInside)
        allButton.isAccessibilityElement = true
        allButton.accessibilityTraits = .button
        addSubview(allButton)

        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            allButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            allButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            allButton.heightAnchor.constraint(equalToConstant: 44),
            allButton.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            allLabel.leadingAnchor.constraint(equalTo: allButton.leadingAnchor),
            allLabel.trailingAnchor.constraint(equalTo: allChevron.leadingAnchor, constant: -3),
            allLabel.centerYAnchor.constraint(equalTo: allButton.centerYAnchor),
            allChevron.trailingAnchor.constraint(equalTo: allButton.trailingAnchor),
            allChevron.centerYAnchor.constraint(equalTo: allButton.centerYAnchor),
            allChevron.widthAnchor.constraint(equalToConstant: 12),

            sortButton.trailingAnchor.constraint(equalTo: allButton.leadingAnchor, constant: -10),
            sortButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            sortButton.widthAnchor.constraint(equalToConstant: 44),
            sortButton.heightAnchor.constraint(equalToConstant: 44),
        ])

        update(total: total, sort: sort, onSort: onSort)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(total: Int?, sort: Int, onSort: @escaping (Int) -> Void) {
        if let total {
            allLabel.text = "全部 \(MobileFormat.count(total))"
            allButton.accessibilityLabel = "全部 \(MobileFormat.count(total)) 条评论"
        } else {
            // 加载中 / 失败：标题行写「全部 ›」不带数字。
            allLabel.text = "全部"
            allButton.accessibilityLabel = "查看全部评论"
        }
        sortButton.menu = UIMenu(children: [
            UIAction(title: PlayerCopy.commentSortHot, state: sort == 0 ? .on : .off) { _ in onSort(0) },
            UIAction(title: PlayerCopy.commentSortLatest, state: sort == 1 ? .on : .off) { _ in onSort(1) },
        ])
    }
}

// MARK: - 评论骨架

/// 评论区骨架：3 行（头像 36 圆 + 两条灰块）。
final class PlayerCommentSkeletonView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<3 {
            stack.addArrangedSubview(makeRow())
        }
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func makeRow() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 12

        let circle = UIView()
        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.backgroundColor = BiliUI.skeletonFill
        circle.layer.cornerRadius = 18
        circle.layer.cornerCurve = .continuous
        NSLayoutConstraint.activate([
            circle.widthAnchor.constraint(equalToConstant: 36),
            circle.heightAnchor.constraint(equalToConstant: 36),
        ])
        row.addArrangedSubview(circle)

        let bars = UIStackView()
        bars.axis = .vertical
        bars.alignment = .leading
        bars.spacing = 8
        bars.addArrangedSubview(PlayerSkeletonBar(width: 96, height: 12))
        bars.addArrangedSubview(PlayerSkeletonBar(width: 220, height: 14))
        row.addArrangedSubview(bars)
        return row
    }
}

// MARK: - 评论空态

/// 评论空态：`bubble.left.and.bubble.right` 40 + 标题（可选动作）。
final class PlayerCommentEmptyView: UIView {
    init(
        title: String = PlayerCopy.commentsEmptyTitle,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "bubble.left.and.bubble.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .regular)
        ))
        icon.tintColor = AppleUI.label3
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 40),
            icon.heightAnchor.constraint(equalToConstant: 40),
        ])

        let titleLabel = UILabel(
            text: title,
            font: AppleUI.font(size: 13, weight: .regular),
            color: AppleUI.label3,
            alignment: .center
        )

        var views: [UIView] = [icon, titleLabel]
        if let actionTitle, let onAction {
            let action = PlayerCommentButton(
                text: actionTitle,
                font: AppleUI.font(size: 13, weight: .regular),
                color: AppleUI.Role.brand,
                minWidth: 0,
                minHeight: AppleUI.Metric.hitArea
            )
            action.onTap = onAction
            action.accessibilityLabel = actionTitle
            views.append(action)
        }

        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 96),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 评论行

/// 一条评论：作者 / 时间 / 正文（3 行 + 展开全文）/ 楼中楼预览 / 页脚（回复 · 赞 · ⋯）。
final class PlayerCommentRowView: UIView {
    var onToggleExpand: (() -> Void)?
    var onLike: (() -> Void)?
    var onReply: (() -> Void)?
    var onCopy: (() -> Void)?
    var onReport: ((Int) -> Void)?
    /// 长按菜单里的「发评论」（聚焦底部输入框）。
    var onCompose: (() -> Void)?
    /// 长按菜单里的「举报」：由页面弹系统理由选择器（红字入口）。
    var onRequestReport: (() -> Void)?

    /// 当前这条评论（长按菜单要用点赞态）。
    private let comment: VideoComment

    /// 举报理由（与 Mac 端同一套 reason code）。
    static let reportReasons: [(title: String, reason: Int)] = [
        ("垃圾广告", 1),
        ("色情低俗", 2),
        ("人身攻击", 3),
        ("引战", 4),
        ("其他", 7),
    ]

    private let playerStyle: Bool

    init(comment: VideoComment, isEnabled: Bool, isExpanded: Bool, playerStyle: Bool = false) {
        self.playerStyle = playerStyle
        self.comment = comment
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: comment.avatarURL, size: 36)
        addSubview(avatar)
        avatar.bindProfile(mid: comment.mid, name: comment.author, avatarURL: comment.avatarURL)

        let content = UIStackView()
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = 4
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        // 头行：昵称 15 Semibold + 时间 13 灰（同行）+ 右侧点赞（图标 + 数字 13 灰）
        let authorLabel = UILabel(
            text: comment.author,
            font: AppleUI.semanticFont(.subheadline, weight: .semibold),
            color: AppleUI.Role.textPrimary
        )
        authorLabel.bindProfile(mid: comment.mid, name: comment.author, avatarURL: comment.avatarURL)
        let header = UIStackView(arrangedSubviews: [
            authorLabel,
            UILabel(
                text: comment.timeText,
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: playerStyle ? PlayerPalette.secondary : AppleUI.Role.textTertiary
            ),
        ])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8
        content.addArrangedSubview(header)

        // 右侧点赞：图标 + 数字（评论要横向比较，数字保留）
        let like = PlayerCommentButton(
            leadingImage: UIImage(
                systemName: comment.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            ),
            text: MobileFormat.count(comment.likeCount),
            font: AppleUI.font(AppleUI.Typeface.caption, numeric: true),
            color: comment.isLiked ? (playerStyle ? PlayerPalette.accent : AppleUI.Role.brand) : (playerStyle ? PlayerPalette.secondary : AppleUI.Role.textTertiary),
            spacing: 3,
            minWidth: 44,
            minHeight: playerStyle ? 44 : 32
        )
        like.onTap = { [weak self] in self?.onLike?() }
        like.isEnabled = isEnabled
        like.accessibilityLabel = "点赞"
        like.accessibilityValue = "\(comment.likeCount)"
        header.addArrangedSubview(like)

        // 正文（最多 3 行；超过 40 字给「展开全文 / 收起全文」）
        let messageGroup = UIStackView()
        messageGroup.axis = .vertical
        messageGroup.alignment = .fill
        messageGroup.spacing = 2
        let message = UILabel(
            text: comment.message,
            font: AppleUI.font(AppleUI.Typeface.body),
            color: AppleUI.Role.textPrimary,
            lines: isExpanded ? 0 : 3
        )
        messageGroup.addArrangedSubview(message)
        if comment.message.count > 40 {
            let expand = PlayerCommentButton(
                text: isExpanded ? PlayerCopy.commentCollapse : PlayerCopy.commentExpand,
                trailingImage: UIImage(
                    systemName: isExpanded ? "chevron.up" : "chevron.down",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
                ),
                font: AppleUI.font(AppleUI.Typeface.meta),
                color: playerStyle ? PlayerPalette.accent : AppleUI.Role.brand,
                spacing: 4,
                minWidth: 0,
                minHeight: playerStyle ? 44 : 28
            )
            expand.onTap = { [weak self] in self?.onToggleExpand?() }
            expand.accessibilityLabel = isExpanded ? PlayerCopy.commentCollapse : PlayerCopy.commentExpand
            messageGroup.addArrangedSubview(expand)
        }
        content.addArrangedSubview(messageGroup)

        // 楼中楼预览（最多 2 条）
        if !comment.replies.isEmpty {
            content.setCustomSpacing(12, after: messageGroup)
            content.addArrangedSubview(makeReplyPreview(comment, isEnabled: isEnabled))
            content.setCustomSpacing(8, after: content.arrangedSubviews.last!)
        } else {
            content.setCustomSpacing(8, after: messageGroup)
        }

        // 页脚：回复 / 赞 / ⋯
        content.addArrangedSubview(makeFooter(comment, isEnabled: isEnabled))

        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor),
            avatar.topAnchor.constraint(equalTo: topAnchor),
            content.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        // 长按 → 系统上下文菜单（发 / 回 / 赞 / 复制 / 举报）。
        let interaction = UIContextMenuInteraction(delegate: self)
        addInteraction(interaction)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 长按菜单

    /// 长按评论行的系统上下文菜单：发评论 / 回复 / 赞 / 复制 / 举报（举报是系统红字）。
    func makeContextMenu() -> UIMenu {
        let compose = UIAction(title: "发评论", image: UIImage(systemName: "square.and.pencil")) { [weak self] _ in
            self?.onCompose?()
        }
        let reply = UIAction(title: "回复", image: UIImage(systemName: "arrowshape.turn.up.left")) { [weak self] _ in
            self?.onReply?()
        }
        let like = UIAction(
            title: comment.isLiked ? "取消赞" : "赞",
            image: UIImage(systemName: comment.isLiked ? "hand.thumbsdown" : "hand.thumbsup")
        ) { [weak self] _ in
            self?.onLike?()
        }
        let copy = UIAction(title: "复制", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
            self?.onCopy?()
        }
        let report = UIAction(
            title: "举报",
            image: UIImage(systemName: "exclamationmark.bubble"),
            attributes: .destructive
        ) { [weak self] _ in
            self?.onRequestReport?()
        }
        return UIMenu(children: [compose, reply, like, copy, report])
    }

    // MARK: 楼中楼

    private func makeReplyPreview(_ comment: VideoComment, isEnabled: Bool) -> UIView {
        let preview = UIStackView()
        preview.axis = .vertical
        preview.alignment = .fill
        preview.spacing = 8
        preview.translatesAutoresizingMaskIntoConstraints = false

        for reply in comment.replies.prefix(2) {
            preview.addArrangedSubview(makeReplyRow(reply))
        }

        if comment.replyCount > comment.replies.count {
            let all = PlayerCommentButton(
                text: PlayerCopy.commentRepliesAll(comment.replyCount),
                font: AppleUI.font(size: 13, weight: .regular),
                color: playerStyle ? PlayerPalette.secondary : AppleUI.label3,
                minWidth: 0,
                minHeight: playerStyle ? 44 : 28
            )
            all.dimsWhenDisabled = false
            all.onTap = { [weak self] in self?.onReply?() }
            all.isEnabled = isEnabled
            all.accessibilityLabel = PlayerCopy.commentRepliesAll(comment.replyCount)
            preview.addArrangedSubview(all)
        }

        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(preview)
        NSLayoutConstraint.activate([
            preview.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 32),
            preview.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
            preview.topAnchor.constraint(equalTo: wrapper.topAnchor),
            preview.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
        ])
        return wrapper
    }

    private func makeReplyRow(_ reply: VideoComment) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 6

        // 楼中楼：整体缩进 32、头像 28、昵称 13、正文 14（最多两行）。
        let avatar = AvatarImageView(url: reply.avatarURL, size: 28)
        row.addArrangedSubview(avatar)
        avatar.bindProfile(mid: reply.mid, name: reply.author, avatarURL: reply.avatarURL)

        let text = UIStackView()
        text.axis = .vertical
        text.alignment = .fill
        text.spacing = 2
        let replyAuthor = UILabel(
            text: reply.author,
            font: AppleUI.font(size: 13, weight: .regular),
            color: AppleUI.Role.textPrimary
        )
        replyAuthor.bindProfile(mid: reply.mid, name: reply.author, avatarURL: reply.avatarURL)
        text.addArrangedSubview(replyAuthor)
        text.addArrangedSubview(UILabel(
            text: reply.message,
            font: AppleUI.font(size: 14, weight: .regular),
            color: AppleUI.Role.textSecondary,
            lines: 2
        ))
        row.addArrangedSubview(text)
        return row
    }

    // MARK: 页脚

    /// 页脚：回复 / ⋯（点赞已移到头行右侧）。
    private func makeFooter(_ comment: VideoComment, isEnabled: Bool) -> UIView {
        let footer = UIStackView()
        footer.axis = .horizontal
        footer.alignment = .center
        footer.spacing = 16

        let reply = PlayerCommentButton(
            text: PlayerCopy.commentReply,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: playerStyle ? PlayerPalette.secondary : AppleUI.Role.textTertiary,
            minWidth: 44,
            minHeight: playerStyle ? 44 : 32
        )
        reply.onTap = { [weak self] in self?.onReply?() }
        reply.isEnabled = isEnabled
        reply.accessibilityLabel = PlayerCopy.commentReply
        footer.addArrangedSubview(reply)

        let spacer = UIView()
        spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
        footer.addArrangedSubview(spacer)

        let more = UIButton(type: .system)
        more.translatesAutoresizingMaskIntoConstraints = false
        more.setImage(
            UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)),
            for: .normal
        )
        more.tintColor = AppleUI.Role.textTertiary
        more.showsMenuAsPrimaryAction = true
        more.menu = makeMoreMenu()
        more.isEnabled = isEnabled
        more.alpha = isEnabled ? 1 : 0.35
        more.accessibilityLabel = PlayerCopy.commentMore
        NSLayoutConstraint.activate([
            more.widthAnchor.constraint(equalToConstant: 44),
            more.heightAnchor.constraint(equalToConstant: playerStyle ? 44 : 30),
        ])
        footer.addArrangedSubview(more)

        return footer
    }

    /// 「⋯」菜单：复制评论 + 举报（5 个理由，与 Mac 端同一套 reason code）。
    func makeMoreMenu() -> UIMenu {
        var children: [UIMenuElement] = [
            UIAction(title: "复制评论", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
                self?.onCopy?()
            },
        ]
        for item in Self.reportReasons {
            children.append(UIAction(title: "举报 · \(item.title)") { [weak self] _ in
                self?.onReport?(item.reason)
            })
        }
        return UIMenu(children: children)
    }
}

// MARK: - 底部输入栏

/// 评论输入栏：头像 + 输入框（占位文案 / 回复目标）+ 发送按钮。
final class PlayerCommentInputBar: UIView {
    var onTextChange: ((String) -> Void)?
    var onSend: (() -> Void)?
    var onCancelReply: (() -> Void)?

    private let avatar = AvatarImageView(url: nil, size: 32)
    private let field = UIView()
    private let textView = UITextView()
    private let placeholder = UILabel()
    private let cancelButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .custom)
    private let sendArrow = UIImageView()
    private let sendSpinner = UIActivityIndicatorView(style: .medium)

    private var textHeight: CGFloat = 20
    private var textHeightConstraint: NSLayoutConstraint!
    private var fieldHeightConstraint: NSLayoutConstraint!
    private var textTrailingConstraint: NSLayoutConstraint!
    private var isPosting = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build() {
        // 输入框底：cardInset + 圆角 18（SwiftUI：RoundedRectangle(cornerRadius: 18)）
        field.translatesAutoresizingMaskIntoConstraints = false
        field.backgroundColor = AppleUI.cardInset
        field.layer.cornerRadius = 18
        field.layer.cornerCurve = .continuous
        addSubview(field)

        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.backgroundColor = .clear
        textView.font = AppleUI.font(AppleUI.Typeface.caption)
        textView.textColor = AppleUI.label
        textView.tintColor = AppleUI.accent
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.delegate = self
        textView.accessibilityLabel = PlayerCopy.commentInputLabel
        textView.setContentHuggingPriority(.defaultLow, for: .vertical)
        textView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        field.addSubview(textView)

        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.text = PlayerCopy.commentInputPlaceholder
        placeholder.font = AppleUI.font(AppleUI.Typeface.caption)
        placeholder.textColor = AppleUI.label3
        placeholder.isUserInteractionEnabled = false
        field.addSubview(placeholder)

        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.setImage(
            UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)),
            for: .normal
        )
        cancelButton.tintColor = AppleUI.label3
        cancelButton.isHidden = true
        cancelButton.accessibilityLabel = "取消回复"
        cancelButton.addAction(UIAction { [weak self] _ in self?.onCancelReply?() }, for: .touchUpInside)
        field.addSubview(cancelButton)

        // 发送按钮：圆形 32，主色（不可发时 0.3）
        sendButton.translatesAutoresizingMaskIntoConstraints = false
        sendButton.layer.cornerRadius = 16
        sendButton.layer.cornerCurve = .continuous
        sendButton.addAction(UIAction { [weak self] _ in self?.onSend?() }, for: .touchUpInside)
        sendButton.accessibilityLabel = PlayerCopy.commentSend
        addSubview(sendButton)

        sendArrow.translatesAutoresizingMaskIntoConstraints = false
        sendArrow.image = UIImage(
            systemName: "arrow.up",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        )
        sendArrow.tintColor = .white
        sendButton.addSubview(sendArrow)

        sendSpinner.translatesAutoresizingMaskIntoConstraints = false
        sendSpinner.color = .white
        sendSpinner.hidesWhenStopped = true
        sendButton.addSubview(sendSpinner)

        avatar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(avatar)

        textHeightConstraint = textView.heightAnchor.constraint(equalToConstant: textHeight)
        fieldHeightConstraint = field.heightAnchor.constraint(equalToConstant: 36)
        textTrailingConstraint = textView.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -12)

        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            avatar.topAnchor.constraint(equalTo: topAnchor, constant: 8),

            field.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 8),
            field.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            field.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            fieldHeightConstraint,

            sendButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            sendButton.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 32),
            sendButton.heightAnchor.constraint(equalToConstant: 32),

            textView.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 12),
            textView.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            textHeightConstraint,
            textTrailingConstraint,

            placeholder.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 12),
            placeholder.centerYAnchor.constraint(equalTo: field.centerYAnchor),

            cancelButton.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -6),
            cancelButton.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            cancelButton.widthAnchor.constraint(equalToConstant: 28),
            cancelButton.heightAnchor.constraint(equalToConstant: 28),

            sendArrow.centerXAnchor.constraint(equalTo: sendButton.centerXAnchor),
            sendArrow.centerYAnchor.constraint(equalTo: sendButton.centerYAnchor),
            sendSpinner.centerXAnchor.constraint(equalTo: sendButton.centerXAnchor),
            sendSpinner.centerYAnchor.constraint(equalTo: sendButton.centerYAnchor),
        ])
    }

    // MARK: 状态

    /// 刷新输入栏（文案 / 回复目标 / 发送状态）。
    func update(text: String, replyTarget: VideoComment?, isPosting: Bool, avatarURL: URL?) {
        if textView.text != text {
            textView.text = text
        }
        placeholder.text = replyTarget.map { "回复 \($0.author)" } ?? PlayerCopy.commentInputPlaceholder
        placeholder.isHidden = !text.isEmpty
        let replying = replyTarget != nil
        cancelButton.isHidden = !replying
        textTrailingConstraint.constant = replying ? -40 : -12
        self.isPosting = isPosting
        avatar.setImage(url: avatarURL)
        refreshSendState()
        updateTextHeight()
    }

    /// 设置输入框文字（发送成功后清空）。
    func setText(_ text: String) {
        textView.text = text
        placeholder.isHidden = !text.isEmpty
        refreshSendState()
        updateTextHeight()
    }

    /// 聚焦输入框。
    func focusInput() {
        textView.becomeFirstResponder()
    }

    /// 收起键盘。
    func dismissKeyboard() {
        textView.resignFirstResponder()
    }

    private var canSend: Bool {
        !textView.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func refreshSendState() {
        sendButton.backgroundColor = canSend ? AppleUI.accent : AppleUI.accent.withAlphaComponent(0.3)
        sendButton.isEnabled = canSend && !isPosting
        sendArrow.isHidden = isPosting
        if isPosting {
            sendSpinner.startAnimating()
        } else {
            sendSpinner.stopAnimating()
        }
    }

    /// 输入框高度：1 行 36，最多 3 行（SwiftUI：lineLimit(1...3) + minHeight 36）。
    private func updateTextHeight() {
        guard textView.bounds.width > 0 else { return }
        let fitting = textView.sizeThatFits(CGSize(width: textView.bounds.width, height: .greatestFiniteMagnitude))
        let height = max(20, ceil(fitting.height))
        guard abs(height - textHeight) > 0.5 else { return }
        textHeight = height
        textHeightConstraint.constant = height
        fieldHeightConstraint.constant = max(36, height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateTextHeight()
    }
}

extension PlayerCommentInputBar: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        placeholder.isHidden = !textView.text.isEmpty
        refreshSendState()
        updateTextHeight()
        onTextChange?(textView.text)
    }
}

// MARK: - 未登录提示条

/// 未登录时的底栏：「登录」+「查看更多评论」（整条可点，登录）。
final class PlayerCommentLoginBar: UIControl {
    var onTap: (() -> Void)?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let login = UILabel(text: "登录", font: AppleUI.font(size: 15, weight: .semibold), color: AppleUI.accent)
        let more = UILabel(text: "查看更多评论", font: AppleUI.font(size: 15, weight: .regular), color: AppleUI.label)
        let stack = UIStackView(arrangedSubviews: [login, more])
        stack.axis = .horizontal
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 50),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "登录，查看更多评论"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTap() {
        onTap?()
    }
}

// MARK: - 长按菜单

/// 评论行的系统上下文菜单：发 / 回 / 赞 / 复制 / 举报（举报是系统红字）。
/// 播放页的评论区与独立评论页共用这一套，两处不会出现两种行样式。
extension PlayerCommentRowView: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            return self.makeContextMenu()
        }
    }
}

// MARK: - 举报理由（系统选择器）

extension UIViewController {
    /// 举报理由：系统 action sheet（红字理由 + 取消在最上）。
    func presentCommentReportReasons(_ onPick: @escaping (Int) -> Void) {
        let sheet = UIAlertController(title: "举报", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "取消", style: .default) { _ in })
        for item in PlayerCommentRowView.reportReasons {
            sheet.addAction(UIAlertAction(title: item.title, style: .destructive) { _ in
                onPick(item.reason)
            })
        }
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }
}
