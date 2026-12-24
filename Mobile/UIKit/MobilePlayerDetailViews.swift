import UIKit

// MARK: - 视频详情页（枯白 design.md §7.5）
//
// 详情页的呈现组件：标题 / 数据行 / UP 行 / 简介 / 操作行。
// 全部用系统语义字体 + `AppleUI.Role` 角色色：不画阴影，圆角 / 分隔线走系统值。

// MARK: - 文案

enum PlayerDetailCopy {
    /// 相对日期：今天 / 昨天 / N 天前 / M月d日。
    static func relativeDay(_ date: Date?) -> String {
        guard let date else { return "" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: Date())
        ).day ?? 0
        if days > 0, days < 7 { return "\(days)天前" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
}

// MARK: - 标题

/// 详情页标题：20 Bold，最多 3 行（超长可展开），右侧收起 / 展开箭头。
final class PlayerDetailTitleView: UIView {
    private let titleLabel = UILabel()
    private let toggleButton = UIButton(type: .system)

    var onToggleExpand: (() -> Void)?

    init(title: String, expanded: Bool) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = title
        titleLabel.font = AppleUI.font(AppleUI.Typeface.sectionTitle)
        titleLabel.textColor = AppleUI.Role.textPrimary
        titleLabel.numberOfLines = expanded ? 0 : 3
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        toggleButton.translatesAutoresizingMaskIntoConstraints = false
        toggleButton.setImage(
            UIImage(
                systemName: expanded ? "chevron.up" : "chevron.down",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            ),
            for: .normal
        )
        toggleButton.tintColor = AppleUI.Role.textTertiary
        toggleButton.addAction(UIAction { [weak self] _ in self?.onToggleExpand?() }, for: .touchUpInside)
        toggleButton.accessibilityLabel = expanded ? "收起标题" : "展开标题"
        addSubview(toggleButton)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: toggleButton.leadingAnchor, constant: -8),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor),

            toggleButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            toggleButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggleButton.widthAnchor.constraint(equalToConstant: 44),
            toggleButton.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 数据行

/// 详情页数据行：「UP 名 · 223.7万播放 · 7607 弹幕 · 昨天」。
///
/// 数字用等宽数字（monospacedDigit），其余文字用系统 13 灰。
final class PlayerDetailStatsRow: UIView {
    init(upName: String, viewCount: Int, danmakuCount: Int, dateText: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let name = UILabel(
            text: upName.isEmpty ? "UP主" : upName,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.Role.textSecondary
        )
        name.lineBreakMode = .byTruncatingTail
        stack.addArrangedSubview(name)

        if viewCount > 0 {
            stack.addArrangedSubview(Self.separator())
            stack.addArrangedSubview(Self.statLabel(number: MobileFormat.count(viewCount), suffix: "播放"))
        }
        if danmakuCount > 0 {
            stack.addArrangedSubview(Self.separator())
            stack.addArrangedSubview(Self.statLabel(number: MobileFormat.count(danmakuCount), suffix: " 弹幕"))
        }
        if !dateText.isEmpty {
            stack.addArrangedSubview(Self.separator())
            let date = UILabel(
                text: dateText,
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: AppleUI.Role.textSecondary
            )
            stack.addArrangedSubview(date)
        }

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(spacer)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func separator() -> UILabel {
        UILabel(
            text: "·",
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.Role.textTertiary
        )
    }

    /// 数字（等宽）+ 单位（常规）拼成一段。
    private static func statLabel(number: String, suffix: String) -> UILabel {
        let base = AppleUI.font(AppleUI.Typeface.caption)
        let mono = AppleUI.font(AppleUI.Typeface.caption, numeric: true)
        let text = NSMutableAttributedString(
            string: number,
            attributes: [.font: mono, .foregroundColor: AppleUI.Role.textSecondary]
        )
        text.append(NSAttributedString(
            string: suffix,
            attributes: [.font: base, .foregroundColor: AppleUI.Role.textSecondary]
        ))
        let label = UILabel(text: nil, font: base, color: AppleUI.Role.textSecondary)
        label.attributedText = text
        return label
    }
}

// MARK: - UP 行

/// UP 行：头像 36 + 昵称 15 + 右侧「关注」胶囊（高 32、圆角 10）。
final class PlayerDetailOwnerRow: UIView {
    private let followButton = UIButton(type: .system)
    private let followLabel = UILabel()

    var onToggleFollow: (() -> Void)?

    init(avatarURL: URL?, name: String, followed: Bool) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: avatarURL, size: 36)
        addSubview(avatar)

        let nameLabel = UILabel(
            text: name.isEmpty ? "UP主" : name,
            font: AppleUI.Semantic.cardTitle,
            color: AppleUI.Role.textPrimary
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        addSubview(nameLabel)

        followLabel.text = followed ? "已关注" : "关注"
        followLabel.font = AppleUI.semanticFont(.subheadline, weight: .semibold)
        followLabel.textColor = followed ? AppleUI.Role.textSecondary : AppleUI.Role.onBrand
        followLabel.textAlignment = .center
        followLabel.translatesAutoresizingMaskIntoConstraints = false
        followButton.addSubview(followLabel)

        followButton.translatesAutoresizingMaskIntoConstraints = false
        followButton.backgroundColor = followed ? AppleUI.Role.surface2 : AppleUI.Role.brand
        followButton.layer.cornerRadius = 10
        followButton.layer.cornerCurve = .continuous
        followButton.clipsToBounds = true
        followButton.addAction(UIAction { [weak self] _ in self?.onToggleFollow?() }, for: .touchUpInside)
        followButton.accessibilityLabel = followed ? "已关注" : "关注"
        followButton.accessibilityTraits = .button
        addSubview(followButton)

        NSLayoutConstraint.activate([
            followLabel.leadingAnchor.constraint(equalTo: followButton.leadingAnchor, constant: 16),
            followLabel.trailingAnchor.constraint(equalTo: followButton.trailingAnchor, constant: -16),
            followLabel.centerYAnchor.constraint(equalTo: followButton.centerYAnchor),

            followButton.heightAnchor.constraint(equalToConstant: 32),
            followButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),

            avatar.leadingAnchor.constraint(equalTo: leadingAnchor),
            avatar.topAnchor.constraint(equalTo: topAnchor),
            avatar.bottomAnchor.constraint(equalTo: bottomAnchor),

            nameLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 10),
            nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: followButton.leadingAnchor, constant: -12),

            followButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            followButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 简介

/// 简介：15 次文字色，最多 2 行 + 「展开」。
final class PlayerDetailDescView: UIView {
    private let descLabel = UILabel()
    private let toggleButton = UIButton(type: .system)

    var onToggleExpand: (() -> Void)?

    init(text: String, expanded: Bool, showsToggle: Bool = true) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        descLabel.text = text
        descLabel.font = AppleUI.font(AppleUI.Typeface.body)
        descLabel.textColor = AppleUI.Role.textSecondary
        descLabel.numberOfLines = expanded ? 0 : 2
        descLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(descLabel)

        toggleButton.translatesAutoresizingMaskIntoConstraints = false
        toggleButton.setTitle(expanded ? "收起" : "展开", for: .normal)
        toggleButton.titleLabel?.font = AppleUI.font(AppleUI.Typeface.meta)
        toggleButton.setTitleColor(AppleUI.Role.link, for: .normal)
        toggleButton.contentHorizontalAlignment = .leading
        toggleButton.addAction(UIAction { [weak self] _ in self?.onToggleExpand?() }, for: .touchUpInside)
        toggleButton.accessibilityLabel = expanded ? "收起简介" : "展开简介"
        toggleButton.isHidden = !showsToggle
        addSubview(toggleButton)

        NSLayoutConstraint.activate([
            descLabel.topAnchor.constraint(equalTo: topAnchor),
            descLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            descLabel.trailingAnchor.constraint(equalTo: trailingAnchor),

            toggleButton.leadingAnchor.constraint(equalTo: leadingAnchor),
            toggleButton.topAnchor.constraint(equalTo: descLabel.bottomAnchor, constant: 2),
            toggleButton.heightAnchor.constraint(equalToConstant: 28),
        ])
        if showsToggle {
            NSLayoutConstraint.activate([
                toggleButton.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        } else {
            NSLayoutConstraint.activate([
                descLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 操作行

/// 操作行里的一个图标按钮：44 圆形底（次级面）+ 18 图标 + 12 标签。
///
/// 选中态图标与文字统一转品牌粉（`AppleUI.Role.brand`）。
final class PlayerDetailActionButton: UIButton {
    enum Glyph {
        case symbol(String)
        case coin
        case share
    }

    private let circle = UIView()
    private let glyphView: UIView
    private let captionLabel = UILabel()

    init(glyph: Glyph, caption: String, active: Bool, onTap: (() -> Void)? = nil) {
        switch glyph {
        case .symbol(let name):
            let image = UIImageView(image: UIImage(
                systemName: name,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
            ))
            image.contentMode = .center
            glyphView = image
        case .coin:
            glyphView = PlayerGlyphView(kind: .coin, color: AppleUI.Role.textSecondary, size: 18)
        case .share:
            glyphView = PlayerGlyphView(kind: .share, color: AppleUI.Role.textSecondary, size: 18)
        }
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let tint = active ? AppleUI.Role.brand : AppleUI.Role.textSecondary
        if let image = glyphView as? UIImageView { image.tintColor = tint }
        if let custom = glyphView as? PlayerGlyphView { custom.setColor(tint) }
        glyphView.translatesAutoresizingMaskIntoConstraints = false

        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.backgroundColor = AppleUI.Role.surface2
        circle.layer.cornerRadius = 22
        circle.layer.cornerCurve = .continuous
        circle.isUserInteractionEnabled = false
        circle.addSubview(glyphView)
        addSubview(circle)

        captionLabel.text = caption
        captionLabel.font = AppleUI.font(AppleUI.Typeface.meta)
        captionLabel.textColor = tint
        captionLabel.textAlignment = .center
        captionLabel.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [circle, captionLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            circle.widthAnchor.constraint(equalToConstant: 44),
            circle.heightAnchor.constraint(equalToConstant: 44),
            glyphView.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            glyphView.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            glyphView.widthAnchor.constraint(equalToConstant: 18),
            glyphView.heightAnchor.constraint(equalToConstant: 18),

            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        if let onTap {
            addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = caption
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 次级功能按钮（稍后再看 / 缓存 / 投屏）：13 灰文字 + 15 图标。
///
/// 用 `UIButton` 而不是 `UIControl`：缓存要挂「下载清晰度」菜单。
final class PlayerDetailSecondaryButton: UIButton {
    init(title: String, systemImage: String, onTap: (() -> Void)? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = AppleUI.Role.textSecondary
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false

        let label = UILabel(
            text: title,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.Role.textSecondary
        )
        label.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 15),
            icon.heightAnchor.constraint(equalToConstant: 15),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
        ])

        if let onTap {
            addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 发丝线分隔。
final class PlayerDetailSeparator: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.hairline
        heightAnchor.constraint(equalToConstant: 0.5).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
