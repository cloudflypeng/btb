import UIKit

// MARK: - 页头（自绘：高 44，上距 9，下距 2 → 总高 55）

/// 消息页 / 系统通知页 / 新增粉丝页共用的自绘页头：
/// 居中标题 + 可选左返回（chevron.left 20 medium 次级色，44 热区）+ 可选右侧控件。
final class MessageTopHeaderView: UIView {
    private let titleLabel: UILabel
    private let backButton: UIButton
    private let onBack: () -> Void
    private var showsBack: Bool

    init(
        title: String,
        font: UIFont,
        color: UIColor,
        showsBack: Bool,
        trailing: UIView? = nil,
        trailingInset: CGFloat = 4,
        onBack: @escaping () -> Void
    ) {
        self.titleLabel = UILabel(text: title, font: font, color: color, alignment: .center)
        self.showsBack = showsBack
        self.onBack = onBack
        self.backButton = UIButton(type: .custom)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        titleLabel.accessibilityTraits = .header
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(titleLabel)

        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.setImage(
            UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)),
            for: .normal
        )
        backButton.tintColor = AppleUI.label2
        backButton.accessibilityLabel = "返回"
        backButton.accessibilityTraits = .button
        backButton.applyPlainPressFeedback()
        backButton.addAction(UIAction { [weak self] _ in self?.onBack() }, for: .touchUpInside)
        addSubview(backButton)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 55),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: topAnchor, constant: 31),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 52),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -52),
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            backButton.centerYAnchor.constraint(equalTo: topAnchor, constant: 31),
            backButton.widthAnchor.constraint(equalToConstant: 44),
            backButton.heightAnchor.constraint(equalToConstant: 44),
        ])

        if let trailing {
            trailing.translatesAutoresizingMaskIntoConstraints = false
            addSubview(trailing)
            NSLayoutConstraint.activate([
                trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -trailingInset),
                trailing.centerYAnchor.constraint(equalTo: topAnchor, constant: 31),
            ])
        }

        backButton.isHidden = !showsBack
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTitle(_ title: String) {
        if titleLabel.text != title { titleLabel.text = title }
    }

    func setShowsBack(_ show: Bool) {
        guard showsBack != show else { return }
        showsBack = show
        backButton.isHidden = !show
    }
}

// MARK: - 三格入口（源尺寸：44×44 圆角 12、20 号图标、12 号标签、每格宽 113、区块高 91）

/// 竖排三点（BiliVerticalDots 的 UIKit 版）：点径 3.3、间距 2.55、总高 15。
final class MessageVerticalDotsView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 2.55
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<3 {
            let dot = UIView()
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.backgroundColor = AppleUI.label2
            dot.layer.cornerRadius = 1.65
            dot.isUserInteractionEnabled = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 3.3),
                dot.heightAnchor.constraint(equalToConstant: 3.3),
            ])
            stack.addArrangedSubview(dot)
        }
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 单个入口（回复与@ / 收到喜欢 / 新增粉丝）：44×44 圆角 12 图标底 + 5 间距 + 12 号标签。
final class MessageEntryTile: ActionControl {
    init(symbol: String, tint: UIColor, title: String, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)

        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = BiliUI.entryFill
        box.layer.cornerRadius = 12
        box.layer.cornerCurve = .continuous
        box.isUserInteractionEnabled = false

        let icon = UIImageView(image: UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        ))
        icon.tintColor = tint
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(icon)
        NSLayoutConstraint.activate([
            box.widthAnchor.constraint(equalToConstant: 44),
            box.heightAnchor.constraint(equalToConstant: 44),
            icon.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),
        ])

        let label = UILabel(text: title, font: AppleUI.font(AppleUI.Typeface.meta), color: AppleUI.label, alignment: .center)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
        label.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [box, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 5
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 113),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.widthAnchor.constraint(equalToConstant: 113),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 113),
        ])

        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 三格入口行：每格宽 113，上距 16、下距 9；源区块高 91。
final class MessageEntriesView: UIView {
    init(
        onRepliesAt: @escaping () -> Void,
        onLikes: @escaping () -> Void,
        onNewFollowers: @escaping () -> Void
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let replies = MessageEntryTile(symbol: "bubble.left.fill", tint: UIColor(hex: 0x74D5AA), title: "回复与@", onTap: onRepliesAt)
        let likes = MessageEntryTile(symbol: "hand.thumbsup.fill", tint: BiliUI.pink, title: "收到喜欢", onTap: onLikes)
        let followers = MessageEntryTile(symbol: "person.fill", tint: UIColor(hex: 0x6AC4ED), title: "新增粉丝", onTap: onNewFollowers)

        let row = UIStackView(arrangedSubviews: [replies, likes, followers])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 0
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            row.widthAnchor.constraint(equalToConstant: 339),
            row.heightAnchor.constraint(equalToConstant: 65),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 骨架态的三格入口占位（44×44 圆角 12 canvasAlt + 48×12 骨架条）。
final class MessageEntriesPlaceholderView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 0
        row.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<3 {
            let block = UIView()
            block.translatesAutoresizingMaskIntoConstraints = false
            block.backgroundColor = BiliUI.canvasAlt
            block.layer.cornerRadius = 12
            block.layer.cornerCurve = .continuous
            let bar = SkeletonBlockView(cornerRadius: 4)
            let column = UIStackView(arrangedSubviews: [block, bar])
            column.axis = .vertical
            column.alignment = .center
            column.spacing = 5
            column.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                column.widthAnchor.constraint(equalToConstant: 113),
                block.widthAnchor.constraint(equalToConstant: 44),
                block.heightAnchor.constraint(equalToConstant: 44),
                bar.widthAnchor.constraint(equalToConstant: 48),
                bar.heightAnchor.constraint(equalToConstant: 12),
            ])
            row.addArrangedSubview(column)
        }
        addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            row.widthAnchor.constraint(equalToConstant: 339),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 会话行（行高 ≥ 64：未读 8 点 + 40 头像 + 标题 17 / 时间 12 + 摘要 13）

final class MessageRowView: ActionControl {
    init(item: BiliMessageItem, isUnread: Bool, showsDivider: Bool, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: true, onTap: onTap)
        backgroundColor = .clear

        let content = UIStackView()
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = AppleUI.Metric.Grid.md
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        if isUnread {
            let dot = UIView()
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.backgroundColor = AppleUI.accent
            dot.layer.cornerRadius = 4
            dot.isUserInteractionEnabled = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 8),
                dot.heightAnchor.constraint(equalToConstant: 8),
            ])
            content.addArrangedSubview(dot)
        }

        content.addArrangedSubview(Self.makeAvatar(item: item))

        let nameLabel = UILabel.apple(item.name, AppleUI.Typeface.cardTitle, color: AppleUI.label)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let timeLabel = UILabel.apple(MobileFormatCache.relativeTime(item.time), AppleUI.Typeface.meta, color: AppleUI.label3, numeric: true)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)

        let topRow = UIStackView(arrangedSubviews: [nameLabel, timeLabel])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = AppleUI.Metric.Grid.sm
        topRow.translatesAutoresizingMaskIntoConstraints = false
        topRow.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let summaryLabel = UILabel.apple(item.summary, AppleUI.Typeface.caption, color: AppleUI.label2)
        summaryLabel.lineBreakMode = .byTruncatingTail
        summaryLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.heightAnchor.constraint(equalToConstant: 18).isActive = true

        let column = UIStackView(arrangedSubviews: [topRow, summaryLabel])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = 2
        column.isUserInteractionEnabled = false
        column.setContentHuggingPriority(.defaultLow, for: .horizontal)
        content.addArrangedSubview(column)

        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
            content.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            content.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
        ])

        if showsDivider {
            let divider = UIView()
            divider.translatesAutoresizingMaskIntoConstraints = false
            divider.backgroundColor = AppleUI.sep
            divider.isUserInteractionEnabled = false
            addSubview(divider)
            NSLayoutConstraint.activate([
                divider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.separatorInset),
                divider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.separatorInset),
                divider.bottomAnchor.constraint(equalTo: bottomAnchor),
                divider.heightAnchor.constraint(equalToConstant: 0.5),
            ])
        }

        isAccessibilityElement = true
        accessibilityLabel = Self.accessibilityText(item: item, isUnread: isUnread)
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func makeAvatar(item: BiliMessageItem) -> UIView {
        if item.kind == .system {
            let circle = UIView()
            circle.translatesAutoresizingMaskIntoConstraints = false
            circle.backgroundColor = AppleUI.accent
            circle.layer.cornerRadius = 20
            circle.isUserInteractionEnabled = false
            let icon = UIImageView(image: UIImage(
                systemName: "bubble.left.and.bubble.right.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            ))
            icon.tintColor = .white
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            circle.addSubview(icon)
            NSLayoutConstraint.activate([
                circle.widthAnchor.constraint(equalToConstant: 40),
                circle.heightAnchor.constraint(equalToConstant: 40),
                icon.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
                icon.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 20),
                icon.heightAnchor.constraint(equalToConstant: 20),
            ])
            return circle
        }

        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        host.backgroundColor = BiliUI.skeletonFill
        host.layer.cornerRadius = 20
        host.clipsToBounds = true
        host.isUserInteractionEnabled = false

        let image = RemoteImageView()
        image.placeholderIcon = "person.crop.circle.fill"
        image.backgroundColor = .clear
        host.addFilling(image)
        image.setImage(url: item.avatarURL)

        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalToConstant: 40),
            host.heightAnchor.constraint(equalToConstant: 40),
        ])
        return host
    }

    private static func accessibilityText(item: BiliMessageItem, isUnread: Bool) -> String {
        let time: String
        if item.time > 0 {
            let date = Date(timeIntervalSince1970: TimeInterval(item.time))
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日 HH:mm"
            time = formatter.string(from: date)
        } else {
            time = ""
        }
        var parts: [String] = []
        if isUnread { parts.append("未读") }
        parts.append(item.name)
        parts.append(item.summary)
        if !time.isEmpty { parts.append(time) }
        return parts.joined(separator: "，")
    }
}

// MARK: - 骨架会话行（40 圆 + 132×14 / 215×14 两条、行高 66、左右内边 16）

final class MessageSkeletonRowView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false

        let circle = SkeletonBlockView(cornerRadius: 20)
        let bar1 = SkeletonBlockView(cornerRadius: 4)
        let bar2 = SkeletonBlockView(cornerRadius: 4)

        let bars = UIStackView(arrangedSubviews: [bar1, bar2])
        bars.axis = .vertical
        bars.alignment = .leading
        bars.spacing = 8

        let row = UIStackView(arrangedSubviews: [circle, bars])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            circle.widthAnchor.constraint(equalToConstant: 40),
            circle.heightAnchor.constraint(equalToConstant: 40),
            bar1.widthAnchor.constraint(equalToConstant: 132),
            bar1.heightAnchor.constraint(equalToConstant: 14),
            bar2.widthAnchor.constraint(equalToConstant: 215),
            bar2.heightAnchor.constraint(equalToConstant: 14),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 空 / 未登录状态（BiliMessageStateView 的 UIKit 版）

final class MessageStateView: UIView {
    init(
        icon: String,
        title: String,
        message: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = UIImageView(image: UIImage(
            systemName: icon,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)
        ))
        iconView.tintColor = BiliUI.ink3
        iconView.contentMode = .center
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 40),
            iconView.heightAnchor.constraint(equalToConstant: 40),
        ])

        let titleLabel = UILabel.bili(title, .rowName(false), color: BiliUI.ink2, alignment: .center)
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        if let message, !message.isEmpty {
            let messageLabel = UILabel.bili(message, .sub12, color: BiliUI.ink3, lines: 0, alignment: .center)
            stack.addArrangedSubview(messageLabel)
        }

        if let actionTitle, let action {
            let control = ActionControl(pressScale: nil, haptic: false, onTap: action)
            let capsule = UIView()
            capsule.translatesAutoresizingMaskIntoConstraints = false
            capsule.backgroundColor = BiliUI.pink
            capsule.layer.cornerRadius = 16
            capsule.layer.cornerCurve = .continuous
            capsule.isUserInteractionEnabled = false
            let label = UILabel.bili(actionTitle, .tag13, color: .white, alignment: .center)
            label.isUserInteractionEnabled = false
            capsule.addFilling(label)
            control.addFilling(capsule, insets: UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0))
            NSLayoutConstraint.activate([
                control.widthAnchor.constraint(equalToConstant: 88),
                control.heightAnchor.constraint(equalToConstant: 44),
            ])
            control.isAccessibilityElement = true
            control.accessibilityLabel = actionTitle
            control.accessibilityTraits = .button
            stack.setCustomSpacing(16, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(control)
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 表格宿主 Cell

/// 复用宿主：每次配置把旧的宿主视图移除，装上新视图并钉满 contentView。
final class MessageHostCell: UITableViewCell {
    private var hostedView: UIView?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func install(_ view: UIView) {
        hostedView?.removeFromSuperview()
        hostedView = view
        view.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: contentView.topAnchor),
            view.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }
}
