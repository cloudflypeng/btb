import UIKit

// MARK: - Bili 字阶 → UIFont（UIKit 版）

/// UIKit 版字号：和 `BiliFontModifier` 同一套缩放（跟随系统字号，封顶 `.extraExtraLarge`），
/// 数字可走等宽数字。`BiliTextStyle` 的规格表在 `BiliTheme.swift`（非 UI）。
extension BiliTextStyle {
    func uiFont(numeric: Bool = false) -> UIFont {
        let spec = self.spec
        let base: UIFont = numeric
            ? UIFont.monospacedDigitSystemFont(ofSize: spec.size, weight: spec.weight)
            : UIFont.systemFont(ofSize: spec.size, weight: spec.weight)
        let metrics = UIFontMetrics(forTextStyle: spec.textStyle)
        let scaled = metrics.scaledFont(for: base, compatibleWith: UITraitCollection.current)
        let cap = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraExtraLarge)
        )
        return scaled.pointSize > cap.pointSize ? cap : scaled
    }
}

extension UILabel {
    /// B 站字阶标签（`biliFont` 的 UIKit 版）。
    static func bili(
        _ text: String? = nil,
        _ style: BiliTextStyle,
        color: UIColor,
        lines: Int = 1,
        alignment: NSTextAlignment = .left,
        numeric: Bool = false
    ) -> UILabel {
        UILabel(text: text, font: style.uiFont(numeric: numeric), color: color, lines: lines, alignment: alignment)
    }
}

// MARK: - 按压反馈（MobilePressStyle / BtbPressableStyle 的 UIKit 版）

/// 可点容器：按下时透明度 0.9（`pressScale` 有值时按 0.96 轻微缩放），
/// 可选 light 触感；减弱动态效果时只变透明度。点按回调走 `onTap`（或标准 target-action）。
class ActionControl: UIControl {
    var onTap: (() -> Void)?
    /// nil：只变透明度（列表行）；0.96：独立按钮轻微缩放。
    var pressScale: CGFloat?
    var pressHaptic: Bool
    private var hapticFired = false

    init(pressScale: CGFloat? = nil, haptic: Bool = true, onTap: (() -> Void)? = nil) {
        self.pressScale = pressScale
        self.pressHaptic = haptic
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addTarget(self, action: #selector(handleTouchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTouchUpInside() {
        onTap?()
    }

    override var isHighlighted: Bool {
        didSet { setPressed(isHighlighted) }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.4 }
    }

    private func setPressed(_ pressed: Bool) {
        guard isEnabled else { return }
        if pressed {
            if pressHaptic && !hapticFired {
                hapticFired = true
                MobileHaptics.light()
            }
        } else {
            hapticFired = false
        }
        let reduce = UIAccessibility.isReduceMotionEnabled
        let scale: CGFloat = (pressed && pressScale != nil && !reduce) ? (pressScale ?? 1) : 1
        let target = CGAffineTransform(scaleX: scale, y: scale)
        UIView.animate(
            withDuration: 0.12,
            delay: 0,
            options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut],
            animations: {
                self.alpha = pressed ? 0.9 : 1
                self.transform = target
            }
        )
    }
}

extension UIButton {
    /// `.plain` 的 UIKit 版：按下降到透明度 0.9（可给轻缩放与 light 触感），
    /// 不走系统自动压暗；和 SwiftUI 的 `MobilePressStyle` 一致。
    func applyMobilePressFeedback(scale: CGFloat? = nil, haptic: Bool = true) {
        removeAction(identifiedBy: UIAction.Identifier("mobilePressDown"), for: .touchDown)
        for event: UIControl.Event in [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit] {
            removeAction(identifiedBy: UIAction.Identifier("mobilePressUp"), for: event)
        }
        let down = UIAction(identifier: UIAction.Identifier("mobilePressDown")) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            if haptic { MobileHaptics.light() }
            let reduce = UIAccessibility.isReduceMotionEnabled
            let s: CGFloat = scale != nil && !reduce ? (scale ?? 1) : 1
            UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.alpha = 0.9
                self.transform = CGAffineTransform(scaleX: s, y: s)
            }
        }
        let up = UIAction(identifier: UIAction.Identifier("mobilePressUp")) { [weak self] _ in
            guard let self else { return }
            UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.alpha = self.isEnabled ? 1 : 0.4
                self.transform = .identity
            }
        }
        addAction(down, for: .touchDown)
        addAction(up, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }
}

// MARK: - 胶囊筛选（BtbPill / MobilePill 的 UIKit 版）

/// 胶囊筛选钮：高 32、圆角 16、左右内边 14、字号 13 semibold；选中反色，未选 chip 底。
final class BiliPillControl: ActionControl {
    private let label = UILabel()
    private let iconView = UIImageView()
    private let badgeHost = UIView()
    private let badgeLabel = UILabel()
    private let stack = UIStackView()

    init(
        title: String,
        isSelected: Bool = false,
        systemImage: String? = nil,
        badge: String? = nil,
        onTap: (() -> Void)? = nil
    ) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)
        layer.cornerRadius = BtbDimensUIKit.controlHeight / 2
        layer.cornerCurve = .continuous

        label.text = title
        label.font = BiliTextStyle.pill.uiFont()
        label.setContentCompressionResistancePriority(.required, for: .horizontal)

        iconView.contentMode = .scaleAspectFit
        iconView.isHidden = systemImage == nil
        if let systemImage {
            iconView.image = UIImage(systemName: systemImage, withConfiguration: UIImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold))
        }
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 14),
            iconView.heightAnchor.constraint(equalToConstant: 14),
        ])

        badgeLabel.font = .systemFont(ofSize: 10, weight: .bold)
        badgeLabel.textColor = .white
        badgeLabel.text = badge
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeHost.backgroundColor = AppThemeUI.brand
        badgeHost.layer.cornerRadius = 8
        badgeHost.translatesAutoresizingMaskIntoConstraints = false
        badgeHost.addSubview(badgeLabel)
        NSLayoutConstraint.activate([
            badgeLabel.leadingAnchor.constraint(equalTo: badgeHost.leadingAnchor, constant: 4),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeHost.trailingAnchor, constant: -4),
            badgeLabel.centerYAnchor.constraint(equalTo: badgeHost.centerYAnchor),
            badgeHost.heightAnchor.constraint(equalToConstant: 16),
            badgeHost.widthAnchor.constraint(greaterThanOrEqualToConstant: 16),
        ])
        badgeHost.isHidden = badge?.isEmpty ?? true
        badgeHost.isUserInteractionEnabled = false

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(badgeHost)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: BtbDimensUIKit.controlHeight),
        ])
        setPillSelected(isSelected)
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private(set) var pillSelected = false

    func setPillSelected(_ selected: Bool) {
        pillSelected = selected
        backgroundColor = selected ? AppThemeUI.selected : AppThemeUI.chip
        label.textColor = selected ? AppThemeUI.selectedText : AppThemeUI.text
        iconView.tintColor = selected ? AppThemeUI.selectedText : AppThemeUI.text
        accessibilityTraits = selected ? [.button, .selected] : .button
    }
}

/// UIKit 侧的尺寸常量（`BtbDimens` 的数值）。
enum BtbDimensUIKit {
    static let radiusSmall: CGFloat = 8
    static let radiusCard: CGFloat = 12
    static let radiusPanel: CGFloat = 16
    static let radiusSheet: CGFloat = 20
    static let controlHeight: CGFloat = 32
}

// MARK: - 分区标题

/// 分区标题行：17 bold 标题（可带图标与数量）+ 右侧可选动作文字（13 medium 次级色）。
final class SectionHeaderView: UIView {
    init(
        title: String,
        systemImage: String? = nil,
        count: Int? = nil,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel(text: title, font: BiliTextStyle.videoTitle.uiFont(), color: AppThemeUI.text)
        titleLabel.font = .systemFont(ofSize: 17, weight: .bold)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 7
        stack.setContentHuggingPriority(.required, for: .horizontal)

        if let systemImage {
            let icon = UIImageView(image: UIImage(systemName: systemImage, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)))
            icon.tintColor = AppThemeUI.text
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 20),
                icon.heightAnchor.constraint(equalToConstant: 20),
            ])
            stack.addArrangedSubview(icon)
        }
        stack.addArrangedSubview(titleLabel)
        if let count, count > 0 {
            let countLabel = UILabel(text: "\(count)", font: .systemFont(ofSize: 13, weight: .regular), color: AppThemeUI.secondary)
            stack.addArrangedSubview(countLabel)
        }

        let row = UIStackView(arrangedSubviews: [stack, UIView()])
        row.axis = .horizontal
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        if let actionTitle, let onAction {
            let action = ActionControl(pressScale: 0.96, haptic: false, onTap: onAction)
            let actionLabel = UILabel(text: actionTitle, font: .systemFont(ofSize: 13, weight: .medium), color: AppThemeUI.secondary)
            actionLabel.isUserInteractionEnabled = false
            action.addFilling(actionLabel, insets: UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 0))
            action.setContentHuggingPriority(.required, for: .horizontal)
            action.isAccessibilityElement = true
            action.accessibilityLabel = actionTitle
            action.accessibilityTraits = .button
            row.addArrangedSubview(action)
            row.trailingAnchor.constraint(equalTo: trailingAnchor).isActive = true
        } else {
            row.trailingAnchor.constraint(equalTo: trailingAnchor).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 空态（BtbStateView / MobileEmptyState 的 UIKit 版）

/// 通用空态：图标（默认 38 light tertiary）+ 标题 16 semibold + 说明 13 secondary + 可选按钮。
final class EmptyStateView: UIView {
    init(
        icon: String,
        title: String,
        message: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil,
        iconSize: CGFloat = 38,
        verticalPadding: CGFloat = 56
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = UIImageView(image: UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: iconSize, weight: .light)))
        iconView.tintColor = AppThemeUI.tertiary
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 16, weight: .semibold), color: AppThemeUI.text, lines: 0, alignment: .center)
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        if let message, !message.isEmpty {
            let messageLabel = UILabel(text: message, font: .systemFont(ofSize: 13), color: AppThemeUI.secondary, lines: 0, alignment: .center)
            stack.addArrangedSubview(messageLabel)
        }
        if let actionTitle, let action {
            let button = PrimaryButton(title: actionTitle, fixedWidth: nil, onTap: action)
            stack.setCustomSpacing(16, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(button)
        }

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: verticalPadding),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -verticalPadding),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -30),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 落地页空态 / 错误态（LandingStates 的 UIKit 版）

/// 通用空态 / 错误态：图标 32 `ink3` + 主文案 15 `ink2` + 副文案 13 `ink3` + 动作 13 `pink`；高 240。
final class LandingStateView: UIView {
    init(icon: String, title: String, subtitle: String? = nil, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = UIImageView(image: UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)))
        iconView.tintColor = BiliUI.ink3
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 36),
            iconView.heightAnchor.constraint(equalToConstant: 36),
        ])

        let titleLabel = UILabel.bili(title, .body, color: BiliUI.ink2, lines: 0, alignment: .center)
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        if let subtitle, !subtitle.isEmpty {
            stack.addArrangedSubview(UILabel.bili(subtitle, .caption, color: BiliUI.ink3, lines: 0, alignment: .center))
        }
        if let actionTitle, let action {
            let button = ActionControl(pressScale: 0.96, haptic: false, onTap: action)
            let label = UILabel.bili(actionTitle, .caption, color: BiliUI.pink)
            label.isUserInteractionEnabled = false
            button.addFilling(label, insets: UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16))
            button.isAccessibilityElement = true
            button.accessibilityLabel = actionTitle
            button.accessibilityTraits = .button
            stack.addArrangedSubview(button)
        }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 240),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 通用错误态：加载失败，请重试 + 重试。
final class LandingErrorView: UIView {
    init(message: String = LandingCopy.errorTitle, onRetry: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let state = LandingStateView(
            icon: "exclamationmark.triangle",
            title: message,
            actionTitle: LandingCopy.errorAction,
            action: onRetry
        )
        addFilling(state)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 提示条（BtbNoticeBanner / MobileErrorBanner 的 UIKit 版）

/// 页面内错误提示条：黄色三角 13 + 文案 13 + 「重试」；chip 底、圆角 12、品牌色 24% 描边。
final class ErrorBannerView: UIView {
    private let label = UILabel()

    /// 接口返回的内部错误码对用户没有意义，统一换成一句能看懂的提示。
    static func userFacing(_ text: String) -> String {
        if text.contains("B 站接口错误") || text.contains("核心错误") {
            return "加载失败，请重试"
        }
        return text
    }

    init(text: String, onRetry: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        layer.borderColor = AppThemeUI.brand.withAlphaComponent(0.24).cgColor

        let icon = UIImageView(image: UIImage(systemName: "exclamationmark.triangle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)))
        icon.tintColor = AppThemeUI.brand
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.setContentHuggingPriority(.required, for: .horizontal)

        label.text = Self.userFacing(text)
        label.font = .systemFont(ofSize: 13)
        label.textColor = AppThemeUI.secondary
        label.numberOfLines = 3

        let retry = ActionControl(pressScale: 0.96, haptic: false, onTap: onRetry)
        let retryLabel = UILabel(text: "重试", font: .systemFont(ofSize: 15, weight: .semibold), color: AppThemeUI.brandText)
        retryLabel.isUserInteractionEnabled = false
        retry.addFilling(retryLabel, insets: UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 4))
        retry.setContentHuggingPriority(.required, for: .horizontal)
        retry.setContentCompressionResistancePriority(.required, for: .horizontal)
        retry.isAccessibilityElement = true
        retry.accessibilityLabel = "重试"
        retry.accessibilityTraits = .button

        let row = UIStackView(arrangedSubviews: [icon, label, retry])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),
            retry.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            retry.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setText(_ text: String) {
        label.text = Self.userFacing(text)
    }
}

// MARK: - 主按钮（MobilePrimaryButton 的 UIKit 版）

/// 主按钮：高 44、胶囊（圆角 22）、左右内边 24 / 最小宽 120；品牌红 #FF0033 + 白字 15 semibold；
/// 按下加深到 #E0002B。
final class PrimaryButton: UIButton {
    private let onTap: () -> Void

    init(title: String, fixedWidth: CGFloat? = nil, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setTitle(title, for: .normal)
        setTitleColor(.white, for: .normal)
        titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        backgroundColor = AppThemeUI.brand
        layer.cornerRadius = 22
        layer.cornerCurve = .continuous
        addTarget(self, action: #selector(tap), for: .touchUpInside)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
        ])
        if let fixedWidth {
            widthAnchor.constraint(equalToConstant: fixedWidth).isActive = true
        } else {
            contentEdgeInsets = UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 24)
            widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tap() {
        guard isEnabled else { return }
        onTap()
    }

    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted ? UIColor(hex: 0xE0002B) : AppThemeUI.brand
            transform = isHighlighted && !UIAccessibility.isReduceMotionEnabled
                ? CGAffineTransform(scaleX: 0.96, y: 0.96)
                : .identity
        }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.4 }
    }
}

// MARK: - 登录门槛（MobileLoginGate 的 UIKit 版）

/// 未登录门槛：图标 64 → 标题 20 bold → 副标题 15 → 主按钮 132×44。
final class LoginGateView: UIView {
    init(
        icon: String = "person.crop.circle",
        title: String,
        message: String,
        showsAppMark: Bool = false,
        onLogin: @escaping () -> Void
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconHost = UIView()
        iconHost.translatesAutoresizingMaskIntoConstraints = false
        iconHost.isAccessibilityElement = false
        if showsAppMark {
            iconHost.addFilling(AppMarkView(size: 64))
        } else {
            let circle = UIView()
            circle.translatesAutoresizingMaskIntoConstraints = false
            circle.backgroundColor = AppThemeUI.surface
            circle.layer.cornerRadius = 32
            let glyph = UIImageView(image: UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .light)))
            glyph.tintColor = AppThemeUI.secondary
            glyph.contentMode = .scaleAspectFit
            glyph.translatesAutoresizingMaskIntoConstraints = false
            circle.addSubview(glyph)
            NSLayoutConstraint.activate([
                glyph.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
                glyph.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
                circle.widthAnchor.constraint(equalToConstant: 64),
                circle.heightAnchor.constraint(equalToConstant: 64),
            ])
            iconHost.addFilling(circle)
        }

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 20, weight: .bold), color: AppThemeUI.text, lines: 0, alignment: .center)
        let messageLabel = UILabel(text: message, font: .systemFont(ofSize: 15), color: AppThemeUI.secondary, lines: 0, alignment: .center)
        let button = PrimaryButton(title: "登录", fixedWidth: 132, onTap: onLogin)

        let stack = UIStackView(arrangedSubviews: [iconHost, titleLabel, messageLabel, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setCustomSpacing(16, after: iconHost)
        stack.setCustomSpacing(8, after: titleLabel)
        stack.setCustomSpacing(24, after: messageLabel)
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -28),
            iconHost.widthAnchor.constraint(equalToConstant: 64),
            iconHost.heightAnchor.constraint(equalToConstant: 64),
            messageLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 300),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 推入页头部（MobileComponents 的 UIKit 版）

/// 推入页返回圆钮：36×36 圆、1pt 描边、chevron.left 17 semibold；热区 44×44。
final class BackCircleButton: UIButton {
    private let circle = UIView()
    private let glyph = UIImageView()

    init(onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        accessibilityLabel = "返回"
        accessibilityTraits = .button

        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.isUserInteractionEnabled = false
        circle.backgroundColor = AppThemeUI.background
        circle.layer.cornerRadius = 18
        circle.layer.borderWidth = 1
        addSubview(circle)

        glyph.image = UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        glyph.tintColor = AppThemeUI.text
        glyph.contentMode = .scaleAspectFit
        glyph.translatesAutoresizingMaskIntoConstraints = false
        circle.addSubview(glyph)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(equalToConstant: 44),
            circle.centerXAnchor.constraint(equalTo: centerXAnchor),
            circle.centerYAnchor.constraint(equalTo: centerYAnchor),
            circle.widthAnchor.constraint(equalToConstant: 36),
            circle.heightAnchor.constraint(equalToConstant: 36),
            glyph.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
        ])
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateBorder()
    }

    private func updateBorder() {
        circle.layer.borderColor = AppThemeUI.divider.resolvedColor(with: traitCollection).cgColor
    }
}

/// 推入页刷新圆钮：32×32 圆、surface 底、arrow.clockwise 14 semibold；热区 44×44。
final class RefreshCircleButton: UIButton {
    private let circle = UIView()

    init(onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addAction(UIAction { [weak self] _ in
            self?.isEnabled = false
            onTap()
        }, for: .touchUpInside)
        accessibilityLabel = "刷新"
        accessibilityTraits = .button

        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.isUserInteractionEnabled = false
        circle.backgroundColor = AppThemeUI.surface
        circle.layer.cornerRadius = 16
        addSubview(circle)

        let glyph = UIImageView(image: UIImage(systemName: "arrow.clockwise", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)))
        glyph.tintColor = AppThemeUI.secondary
        glyph.contentMode = .scaleAspectFit
        glyph.translatesAutoresizingMaskIntoConstraints = false
        circle.addSubview(glyph)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(equalToConstant: 44),
            circle.centerXAnchor.constraint(equalTo: centerXAnchor),
            circle.centerYAnchor.constraint(equalTo: centerYAnchor),
            circle.widthAnchor.constraint(equalToConstant: 32),
            circle.heightAnchor.constraint(equalToConstant: 32),
            glyph.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.4 }
    }

    func unlock() {
        isEnabled = true
    }
}

/// 推入页头部：第一行返回圆钮，第二行左对齐 20 bold 标题（可带副标题与右侧控件）。
final class PushedHeaderView: UIView {
    init(title: String, subtitle: String? = nil, trailing: UIView? = nil, onBack: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let back = BackCircleButton(onTap: onBack)
        let backRow = UIStackView(arrangedSubviews: [back, UIView()])
        backRow.axis = .horizontal
        backRow.alignment = .center
        backRow.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 20, weight: .bold), color: AppThemeUI.text)
        let titleStack = UIStackView(arrangedSubviews: [titleLabel])
        titleStack.axis = .horizontal
        titleStack.alignment = .center
        titleStack.spacing = 10
        if let subtitle, !subtitle.isEmpty {
            let sub = UILabel(text: subtitle, font: .systemFont(ofSize: 12), color: AppThemeUI.secondary)
            titleStack.addArrangedSubview(sub)
        }
        titleStack.addArrangedSubview(UIView())
        if let trailing {
            titleStack.addArrangedSubview(trailing)
        }
        titleStack.translatesAutoresizingMaskIntoConstraints = false

        let outer = UIStackView(arrangedSubviews: [backRow, titleStack])
        outer.axis = .vertical
        outer.alignment = .fill
        outer.spacing = 8
        outer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(outer)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            outer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            outer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            outer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            backRow.heightAnchor.constraint(equalToConstant: 44),
            titleStack.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        // 标题行比返回行多缩进 4（12 + 4 = 16）。
        titleStack.layoutMargins = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 0)
        titleStack.isLayoutMarginsRelativeArrangement = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 点赞心形（MobileLikeHeart 的 UIKit 版）

/// 点赞心形：scale 1.25 → 1（260ms）后停 450ms 淡出；减弱动效时不弹跳。
final class LikeHeartView: UIView {
    private let heart = UIImageView(
        image: UIImage(systemName: "heart.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 58, weight: .bold))
    )
    private var hideTask: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        clipsToBounds = false

        heart.tintColor = .white
        heart.contentMode = .scaleAspectFit
        heart.translatesAutoresizingMaskIntoConstraints = false
        heart.layer.shadowColor = UIColor.black.cgColor
        heart.layer.shadowOpacity = 0.28
        heart.layer.shadowRadius = 6
        heart.layer.shadowOffset = CGSize(width: 0, height: 2)
        heart.isHidden = true
        addSubview(heart)
        NSLayoutConstraint.activate([
            heart.centerXAnchor.constraint(equalTo: centerXAnchor),
            heart.centerYAnchor.constraint(equalTo: centerYAnchor),
            widthAnchor.constraint(equalToConstant: 76),
            heightAnchor.constraint(equalToConstant: 76),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 在当前心形位置播放一次。
    func pop() {
        hideTask?.cancel()
        heart.isHidden = false
        heart.layer.removeAllAnimations()
        let reduce = UIAccessibility.isReduceMotionEnabled
        if reduce {
            heart.transform = .identity
            heart.alpha = 1
        } else {
            heart.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
            heart.alpha = 1
            UIView.animate(
                withDuration: 0.30,
                delay: 0,
                usingSpringWithDamping: 0.70,
                initialSpringVelocity: 0.4,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.heart.transform = .identity
            }
        }
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard let self, !Task.isCancelled else { return }
            UIView.animate(withDuration: reduce ? 0 : 0.15, animations: {
                self.heart.alpha = 0
            }, completion: { _ in
                self.heart.isHidden = true
                self.heart.alpha = 1
            })
        }
    }
}

// MARK: - 无限滚动页脚（BtbInfiniteScrollFooter 的 UIKit 版）

/// 列表底部：失败「加载失败，点击重试」/ 加载中转圈 / 「没有更多了」；高 52。
final class InfiniteFooterView: UIView {
    var onLoadMore: (() -> Void)?
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let retryButton = UIButton(type: .custom)
    private let endLabel = UILabel(text: "没有更多了", font: .systemFont(ofSize: 12), color: AppThemeUI.tertiary, alignment: .center)
    /// 加载中的文案（nil = 不显示，只有转圈）。
    private let loadingLabel = UILabel(text: "", font: .systemFont(ofSize: 13), color: AppThemeUI.secondary, alignment: .center)

    private(set) var isLoading = false
    private(set) var hasMore = true
    private(set) var failed = false

    init(
        onLoadMore: (() -> Void)? = nil,
        loadingText: String? = nil,
        retryText: String = "加载失败，点击重试",
        spinnerSize: CGFloat = 13
    ) {
        self.onLoadMore = onLoadMore
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        spinner.color = AppThemeUI.secondary
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        if spinnerSize > 0 {
            spinner.transform = CGAffineTransform(scaleX: spinnerSize / 13, y: spinnerSize / 13)
        }

        loadingLabel.text = loadingText ?? ""
        loadingLabel.isHidden = (loadingText ?? "").isEmpty

        let stack = UIStackView(arrangedSubviews: [spinner, loadingLabel])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        retryButton.setTitle(retryText, for: .normal)
        retryButton.setTitleColor(AppThemeUI.secondary, for: .normal)
        retryButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .medium)
        retryButton.translatesAutoresizingMaskIntoConstraints = false
        retryButton.addAction(UIAction { [weak self] _ in self?.onLoadMore?() }, for: .touchUpInside)
        retryButton.isHidden = true
        addSubview(retryButton)

        addFilling(endLabel)
        endLabel.isHidden = false

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 52),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            retryButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            retryButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            retryButton.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(isLoading: Bool, hasMore: Bool, failed: Bool, endText: String = "没有更多了") {
        self.isLoading = isLoading
        self.hasMore = hasMore
        self.failed = failed
        spinner.isHidden = !isLoading
        if isLoading { spinner.startAnimating() } else { spinner.stopAnimating() }
        retryButton.isHidden = !failed
        endLabel.text = endText
        endLabel.isHidden = isLoading || failed || hasMore
    }

    /// 滚动到页脚附近时调用：满足条件就触发加载下一页（一次）。
    func triggerIfNeeded() {
        guard hasMore, !isLoading, !failed else { return }
        onLoadMore?()
    }
}

// MARK: - 离线细条（MobileOfflineBanner 的 UIKit 版）

/// 「当前无网络连接」12 `ink3`，高 24；只在无网时出现。
final class OfflineBannerView: UIView {
    private let label = UILabel.bili(MobileWaitCopy.offlineTitle, .sub12, color: BiliUI.ink3, alignment: .center)
    private var heightConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        addFilling(label)
        let c = heightAnchor.constraint(equalToConstant: 24)
        c.priority = .required
        c.isActive = true
        heightConstraint = c
        arm()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func arm() {
        observeModel({ _ = MobileNetworkMonitor.shared.isOffline }, onChange: { [weak self] in
            self?.apply()
            self?.arm()
        })
        apply()
    }

    private func apply() {
        let offline = MobileNetworkMonitor.shared.isOffline
        isHidden = !offline
        heightConstraint?.constant = offline ? 24 : 0
        backgroundColor = offline ? BiliUI.canvasAlt : .clear
    }
}

// MARK: - 继续观看进度条（PlaybackProgressBar 的 UIKit 版）

/// 封面底部 2.5pt 的观看进度条：黑 28% 底 + 粉色进度。
final class ResumeProgressBarView: UIView {
    private let fill = UIView()
    private let fraction: CGFloat

    init(fraction: Double, height: CGFloat = 2.5) {
        self.fraction = CGFloat(min(max(fraction, 0), 1))
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.28)
        clipsToBounds = true
        fill.backgroundColor = AppThemeUI.brand
        fill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(fill)
        NSLayoutConstraint.activate([
            fill.topAnchor.constraint(equalTo: topAnchor),
            fill.bottomAnchor.constraint(equalTo: bottomAnchor),
            fill.leadingAnchor.constraint(equalTo: leadingAnchor),
            heightAnchor.constraint(equalToConstant: height),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        fill.frame = CGRect(x: 0, y: 0, width: bounds.width * fraction, height: bounds.height)
    }
}

// MARK: - 模型观察小工具

extension UIViewController {
    /// 挂上 `AppModel` 的观察循环：`read` 里读到哪些属性，变一个就触发一次 `apply`。
    func observeLegacyModel(read: @escaping () -> Void, apply: @escaping () -> Void) {
        withObservationTracking(read, onChange: {
            Task { @MainActor [weak self] in
                _ = self
                apply()
            }
        })
    }
}

// MARK: - 横屏播放宿主（LandscapePlayerHost 的 UIKit 版）

/// 番剧 / 直播页的全屏横屏播放容器：只允许横屏、隐藏状态栏与 Home 指示条。
final class LandscapePlayerHostController: UIViewController {
    private let content: UIView

    init(content: UIView) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.addFilling(content)
    }
}
