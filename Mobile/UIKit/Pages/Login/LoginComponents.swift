import UIKit

// MARK: - 小控件（登录页内部使用）

/// 动态描边容器（CALayer 的 borderColor 不会随浅 / 深色自动刷新，这里统一在 trait 变化时重设）。
final class LoginBorderedBox: UIView {
    init(cornerRadius: CGFloat = 6, borderColor: UIColor = AppThemeUI.divider, borderWidth: CGFloat = 1) {
        self.borderColor = borderColor
        self.borderWidth = borderWidth
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.borderWidth = borderWidth
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private let borderColor: UIColor
    private let borderWidth: CGFloat

    private func updateBorder() {
        layer.borderColor = borderColor.resolvedColor(with: traitCollection).cgColor
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateBorder()
    }
}

/// 账号行里的「切换」小描边按钮：视觉上是 `.bordered` + `.controlSize(.small)`，热区 44 高。
final class LoginSwitchAccountControl: ActionControl {
    init(title: String = "切换", onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)
        let label = UILabel(text: title, font: .systemFont(ofSize: 12.5, weight: .medium), color: AppThemeUI.text)
        label.isUserInteractionEnabled = false

        let box = LoginBorderedBox(cornerRadius: 6)
        box.isUserInteractionEnabled = false
        box.addFilling(label, insets: UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10))
        addSubview(box)

        NSLayoutConstraint.activate([
            box.centerXAnchor.constraint(equalTo: centerXAnchor),
            box.centerYAnchor.constraint(equalTo: centerYAnchor),
            widthAnchor.constraint(equalTo: box.widthAnchor),
            heightAnchor.constraint(equalToConstant: 44),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 扫码态里的文字按钮：15 semibold 品牌色，高 44（`刷新二维码` / `重新生成` 之外的 plain 钮）。
final class LoginQRRefreshControl: ActionControl {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)
        let label = UILabel(text: title, font: .systemFont(ofSize: 15, weight: .semibold), color: AppThemeUI.brandText)
        label.isUserInteractionEnabled = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            heightAnchor.constraint(equalToConstant: 44),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 扫码失败态的主按钮（`.borderedProminent` + brand）：白字 15 semibold、品牌红底、圆角 8。
final class LoginProminentButtonControl: ActionControl {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)
        backgroundColor = AppThemeUI.brand
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        let label = UILabel(text: title, font: .systemFont(ofSize: 15, weight: .semibold), color: .white)
        label.isUserInteractionEnabled = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            heightAnchor.constraint(equalToConstant: 44),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 底部协议链接按钮：13 semibold 品牌色，高 44 热区。
final class LoginTermLinkControl: ActionControl {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: false, onTap: onTap)
        let label = UILabel(text: title, font: .systemFont(ofSize: 13, weight: .semibold), color: AppThemeUI.brandText)
        label.isUserInteractionEnabled = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            heightAnchor.constraint(equalToConstant: 44),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
