import UIKit

// MARK: - 未登录 / 已登录占位头像

/// 未登录头像位：64 圆、`AppleUI.cardInset` 底、34 小电视脸 `BiliUI.ink3`。
final class ProfilePlaceholderAvatarView: UIView {
    init(size: CGFloat = 64, iconSize: CGFloat = 34) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.cardInset
        layer.cornerRadius = size / 2
        clipsToBounds = true
        isAccessibilityElement = false

        let icon = ProfileIconView(kind: .tvFace)
        icon.tintColor = BiliUI.ink3
        addSubview(icon)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: iconSize),
            icon.heightAnchor.constraint(equalToConstant: iconSize),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 我的：登录按钮（粉色实心胶囊）

/// 未登录状态下的「登录」按钮：视觉高 32、左右 16、圆角 16，热区 44。
final class ProfileLoginButtonControl: ActionControl {
    init(onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)

        let capsule = UIView()
        capsule.translatesAutoresizingMaskIntoConstraints = false
        capsule.isUserInteractionEnabled = false
        capsule.backgroundColor = AppleUI.accent
        capsule.layer.cornerRadius = 16
        capsule.layer.cornerCurve = .continuous
        addSubview(capsule)

        let label = UILabel(text: "登录", font: AppleUI.font(AppleUI.Typeface.body), color: .white)
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        capsule.addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            capsule.centerYAnchor.constraint(equalTo: centerYAnchor),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.heightAnchor.constraint(equalToConstant: 32),
            label.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: capsule.centerYAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "登录"
        accessibilityTraits = .button
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 我的：三列数据

/// 动态 / 关注 / 粉丝列：数字 17 medium 等宽 + 标签 12 `label3`，项间距 4，最小高 44。
final class ProfileStatColumnControl: ActionControl {
    init(value: Int, label: String, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)

        let valueLabel = UILabel(
            text: MobileFormat.count(value),
            font: AppleUI.font(AppleUI.Typeface.cardTitle, numeric: true),
            color: AppleUI.label,
            alignment: .center
        )
        let nameLabel = UILabel(
            text: label,
            font: AppleUI.font(AppleUI.Typeface.meta),
            color: AppleUI.label3,
            alignment: .center
        )
        let stack = UIStackView(arrangedSubviews: [valueLabel, nameLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = AppleUI.Metric.Grid.xs
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: AppleUI.Metric.hitArea),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "\(label) \(value)"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 我的：四宫格

enum ProfileGridIconKind {
    case offline
    case history
    case favorites
    case watchLater
}

/// 四宫格单元：图标 26×26 `BiliUI.blue` + 标题 13 `label`，高 82。
final class ProfileGridCellControl: ActionControl {
    init(title: String, icon: ProfileGridIconKind, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)

        let iconHost = UIView()
        iconHost.translatesAutoresizingMaskIntoConstraints = false
        iconHost.isUserInteractionEnabled = false
        iconHost.tintColor = BiliUI.blue

        switch icon {
        case .offline:
            iconHost.addSubview(ProfileIconView(kind: .offline))
        case .history:
            iconHost.addSubview(ProfileIconView(kind: .history))
        case .watchLater:
            iconHost.addSubview(ProfileIconView(kind: .watchLater))
        case .favorites:
            let star = UIImageView(image: UIImage(
                systemName: "star",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 23, weight: .regular)
            ))
            star.translatesAutoresizingMaskIntoConstraints = false
            star.tintColor = BiliUI.blue
            star.contentMode = .scaleAspectFit
            iconHost.addSubview(star)
            NSLayoutConstraint.activate([
                star.centerXAnchor.constraint(equalTo: iconHost.centerXAnchor),
                star.centerYAnchor.constraint(equalTo: iconHost.centerYAnchor),
                star.widthAnchor.constraint(equalToConstant: 26),
                star.heightAnchor.constraint(equalToConstant: 26),
            ])
        }

        if let drawn = iconHost.subviews.first as? ProfileIconView {
            drawn.tintColor = BiliUI.blue
            NSLayoutConstraint.activate([
                drawn.centerXAnchor.constraint(equalTo: iconHost.centerXAnchor),
                drawn.centerYAnchor.constraint(equalTo: iconHost.centerYAnchor),
                drawn.widthAnchor.constraint(equalToConstant: 26),
                drawn.heightAnchor.constraint(equalToConstant: 26),
            ])
        }

        let label = UILabel(
            text: title,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label,
            lines: 1,
            alignment: .center
        )
        label.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [iconHost, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = AppleUI.Metric.Grid.sm
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 82),
            iconHost.widthAnchor.constraint(equalToConstant: 26),
            iconHost.heightAnchor.constraint(equalToConstant: 26),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),
        ])

        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 我的：消息入口行（规格 §11.2）

/// 未读数角标：品牌粉底 + 品牌底色文字（浅色白 / 深色近黑），13 Semibold，圆角 8。
/// 未读数为 0 时整块隐藏（不显示空角标）。
final class ProfileUnreadBadgeView: UIView {
    private let label: UILabel

    init(count: Int) {
        label = UILabel(
            text: Self.text(for: count),
            font: AppleUI.font(size: 13, weight: .semibold),
            color: AppleUI.Role.onBrand,
            alignment: .center
        )
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.brand
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        clipsToBounds = true
        isUserInteractionEnabled = false

        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 20),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        isHidden = count <= 0
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 角标文案：超过 99 显示 99+。
    static func text(for count: Int) -> String {
        if count <= 0 { return "" }
        return count > 99 ? "99+" : String(count)
    }

    func setCount(_ count: Int) {
        label.text = Self.text(for: count)
        isHidden = count <= 0
    }
}

/// 「我的」页的消息入口行：message.fill 22 品牌粉（彩色图标、不套次级面底）
/// + 标题 17 Regular「消息」+ 右侧未读角标（0 时不显示）/ chevron.right 13 灰。
/// 整行可点，图标本身也是按钮（命中区高 44）。
final class ProfileMessageRowControl: ActionControl {
    private let badge: ProfileUnreadBadgeView

    init(unreadCount: Int, onTap: @escaping () -> Void) {
        badge = ProfileUnreadBadgeView(count: unreadCount)
        super.init(pressScale: nil, haptic: true, onTap: onTap)
        backgroundColor = AppleUI.card
        layer.cornerRadius = AppleUI.Radius.group
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let iconButton = UIButton(type: .custom)
        iconButton.translatesAutoresizingMaskIntoConstraints = false
        iconButton.setImage(
            UIImage(systemName: "message.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)),
            for: .normal
        )
        iconButton.tintColor = AppleUI.Role.brand
        iconButton.isAccessibilityElement = false
        iconButton.addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        addSubview(iconButton)

        let label = UILabel(
            text: "消息",
            font: AppleUI.font(size: 17, weight: .regular),
            color: AppleUI.label
        )
        label.isUserInteractionEnabled = false

        let spacer = UIView()
        spacer.isUserInteractionEnabled = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        ))
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = AppleUI.label3
        chevron.contentMode = .scaleAspectFit
        chevron.isUserInteractionEnabled = false
        chevron.setContentHuggingPriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [iconButton, label, spacer, badge, chevron])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 10
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 56),
            iconButton.widthAnchor.constraint(equalToConstant: 24),
            iconButton.heightAnchor.constraint(equalToConstant: 44),
            chevron.widthAnchor.constraint(equalToConstant: 8),
            chevron.heightAnchor.constraint(equalToConstant: 14),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "消息"
        accessibilityTraits = .button
        applyUnreadAccessibility(unreadCount: unreadCount)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 更新未读数（0 时不显示角标）。
    func setUnreadCount(_ count: Int) {
        badge.setCount(count)
        applyUnreadAccessibility(unreadCount: count)
    }

    private func applyUnreadAccessibility(unreadCount: Int) {
        if unreadCount > 0 {
            accessibilityValue = "\(unreadCount) 条未读消息"
        } else {
            accessibilityValue = nil
        }
    }
}

// MARK: - 我的：服务行（设置）

/// 「我的服务」里的设置行：高 52、卡片底、圆角 10、齿轮粉 + 标题 15 + 右箭头。
final class ProfileSettingRowControl: ActionControl {
    init(onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        backgroundColor = AppleUI.card
        layer.cornerRadius = AppleUI.Radius.group
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let gear = ProfileIconView(kind: .hexGear)
        gear.tintColor = AppleUI.accent

        let label = UILabel(text: "设置", font: AppleUI.font(AppleUI.Typeface.body), color: AppleUI.label)
        label.isUserInteractionEnabled = false

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        ))
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = AppleUI.label3
        chevron.contentMode = .scaleAspectFit
        chevron.isUserInteractionEnabled = false

        let spacer = UIView()
        spacer.isUserInteractionEnabled = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [gear, label, spacer, chevron])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = AppleUI.Metric.Grid.md
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 52),
            gear.widthAnchor.constraint(equalToConstant: 22),
            gear.heightAnchor.constraint(equalToConstant: 22),
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 18),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.cardPadH),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.cardPadH),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "设置"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 我的：退出登录文字按钮

/// 「退出登录」：15 常规、粉色 `AppleUI.accent`、高 44 居中。
final class ProfileLogoutControl: ActionControl {
    init(onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        let label = UILabel(
            text: "退出登录",
            font: AppleUI.font(AppleUI.Typeface.body),
            color: AppleUI.accent,
            alignment: .center
        )
        label.isUserInteractionEnabled = false
        addFilling(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "退出登录"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 登录门槛页（MobileLoginPrompt 的 UIKit 版）

/// 未登录提示整页：`LoginGateView` 垂直居中，可滚动。
final class ProfileLoginPromptView: UIView {
    init(title: String, message: String, onLogin: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        addFilling(scrollView)

        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)

        let gate = LoginGateView(
            icon: "person.crop.circle",
            title: title,
            message: message,
            onLogin: onLogin
        )
        content.addSubview(gate)

        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor),

            gate.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            gate.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            gate.leadingAnchor.constraint(greaterThanOrEqualTo: content.leadingAnchor, constant: 28),
            gate.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -28),
            gate.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 24),
            gate.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -24),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 粉丝行（MobileFollowingRow 的 UIKit 版）

/// 小徽章：高 16、左右 6、圆角 8 胶囊、9.5 字号。
final class ProfileBadgeView: UIView {
    init(text: String, weight: UIFont.Weight = .semibold, foreground: UIColor, background: UIColor) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = background
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        isUserInteractionEnabled = false

        let label = UILabel(text: text, font: .systemFont(ofSize: 9.5, weight: weight), color: foreground)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 16),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 粉丝 / 关注列表行：头像 46 + 名称 14 semibold + 徽章 + 签名 11.5 + 右箭头；高 68、圆角 12。
final class ProfileFollowerRowView: HomeActionControl {
    init(follower up: FollowingUP, onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let avatar = AvatarImageView(url: up.avatarURL, size: 46)

        let nameLabel = UILabel(
            text: up.name,
            font: .systemFont(ofSize: 14, weight: .semibold),
            color: AppThemeUI.text
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let badges = UIStackView()
        badges.axis = .horizontal
        badges.alignment = .center
        badges.spacing = 6
        badges.isUserInteractionEnabled = false
        if up.isSpecial {
            badges.addArrangedSubview(ProfileBadgeView(
                text: "特别关注",
                foreground: AppThemeUI.brand,
                background: AppThemeUI.brand.withAlphaComponent(0.12)
            ))
        }
        if up.isMutual {
            badges.addArrangedSubview(ProfileBadgeView(
                text: "互关",
                foreground: AppThemeUI.secondary,
                background: AppThemeUI.chip
            ))
        }
        if !up.officialDesc.isEmpty {
            let desc = ProfileBadgeView(
                text: up.officialDesc,
                weight: .medium,
                foreground: AppThemeUI.secondary,
                background: AppThemeUI.chip
            )
            badges.addArrangedSubview(desc)
        }
        badges.isHidden = badges.arrangedSubviews.isEmpty

        let topRow = UIStackView(arrangedSubviews: [nameLabel, badges])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 6
        topRow.isUserInteractionEnabled = false
        topRow.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let signText = up.sign.isEmpty ? "UP 主 · UID \(up.mid)" : up.sign
        let signLabel = UILabel(
            text: signText,
            font: .systemFont(ofSize: 11.5),
            color: AppThemeUI.secondary
        )
        signLabel.lineBreakMode = .byTruncatingTail
        signLabel.isUserInteractionEnabled = false

        let texts = UIStackView(arrangedSubviews: [topRow, signLabel])
        texts.axis = .vertical
        texts.alignment = .leading
        texts.spacing = 3
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        ))
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = AppThemeUI.tertiary
        chevron.contentMode = .scaleAspectFit
        chevron.isUserInteractionEnabled = false
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [avatar, texts, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        // signLabel / topRow 需要限制在 texts 宽度内，避免把行撑宽。
        signLabel.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor).isActive = true
        topRow.widthAnchor.constraint(lessThanOrEqualTo: texts.widthAnchor).isActive = true

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 68),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        self.onTap(onTap)
        isAccessibilityElement = true
        accessibilityLabel = up.name
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
