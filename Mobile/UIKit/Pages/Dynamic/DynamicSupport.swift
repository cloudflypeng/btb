import UIKit
import CoreText

// MARK: - 可点控件（整块接收触摸，子视图不抢）

/// `ActionControl` 的卡片 / 行版本：`hitTest` 固定返回自己，子视图（图片、标签）不抢触摸。
class DynamicHitControl: ActionControl {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }
}

// MARK: - 竖向三点（BiliVerticalDots 的 UIKit 版）

/// 3 个 3.3pt 圆点、间距 2.55，竖向排列。
final class DynamicVerticalDotsView: UIView {
    init(color: UIColor) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 2.55
        stack.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<3 {
            let dot = UIView()
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.backgroundColor = color
            dot.layer.cornerRadius = 1.65
            dot.layer.cornerCurve = .continuous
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
            widthAnchor.constraint(equalToConstant: 4),
            heightAnchor.constraint(equalToConstant: 15.2),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 底部蒙层渐变（cover 底部 48pt）

final class DynamicGradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(colors: [UIColor], locations: [NSNumber]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        guard let gradient = layer as? CAGradientLayer else { return }
        gradient.colors = colors.map(\.cgColor)
        gradient.locations = locations
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 消息空态（BiliMessageStateView 的 UIKit 版）

/// 图标 32 ink3（高 40）→ 主文案 15 regular ink2 → 副文案 12 ink3 → 可选粉色胶囊按钮 88×32。
final class DynamicMessageStateView: UIView {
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
        iconView.tintColor = AppleUI.Role.textTertiary
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.heightAnchor.constraint(equalToConstant: 40),
            iconView.widthAnchor.constraint(equalToConstant: 40),
        ])

        let titleLabel = UILabel(
            text: title,
            font: AppleUI.font(AppleUI.Typeface.body),
            color: AppleUI.Role.textSecondary,
            lines: 0,
            alignment: .center
        )
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        if let message, !message.isEmpty {
            stack.addArrangedSubview(UILabel(
                text: message,
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textTertiary,
                lines: 0,
                alignment: .center
            ))
        }
        if let actionTitle, let action {
            let control = ActionControl(pressScale: 0.96, haptic: false, onTap: action)
            control.translatesAutoresizingMaskIntoConstraints = false
            let pill = UIView()
            pill.translatesAutoresizingMaskIntoConstraints = false
            pill.isUserInteractionEnabled = false
            pill.backgroundColor = AppleUI.Role.brand
            pill.layer.cornerRadius = 16
            pill.layer.cornerCurve = .continuous
            let label = UILabel(
                text: actionTitle,
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.onBrand
            )
            label.isUserInteractionEnabled = false
            pill.addFilling(label)
            control.addSubview(pill)
            NSLayoutConstraint.activate([
                control.widthAnchor.constraint(equalToConstant: 88),
                control.heightAnchor.constraint(equalToConstant: 44),
                pill.leadingAnchor.constraint(equalTo: control.leadingAnchor),
                pill.trailingAnchor.constraint(equalTo: control.trailingAnchor),
                pill.centerYAnchor.constraint(equalTo: control.centerYAnchor),
                pill.heightAnchor.constraint(equalToConstant: 32),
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

// MARK: - 最常访问昵称（12 号字、两行行距 13.3）

/// CoreText 按 68 宽折行后逐行画，行距压到 13.3（与 `BiliFrequentName` 一致）。
final class DynamicFrequentNameView: UIView {
    private let firstLabel = UILabel()
    private let secondLabel = UILabel()
    private let lineHeight: CGFloat

    init(text: String) {
        let font = BiliTextStyle.sub12.uiFont()
        lineHeight = font.pointSize * (13.3 / 12.0)
        let lines = Self.split(text: text, font: font)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        for (index, label) in [firstLabel, secondLabel].enumerated() {
            label.font = font
            label.textColor = BiliUI.ink2
            label.textAlignment = .center
            label.lineBreakMode = .byTruncatingTail
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.9
            label.text = index < lines.count ? lines[index] : nil
            label.isHidden = index >= lines.count
            addSubview(label)
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 69),
            heightAnchor.constraint(equalToConstant: 28),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        firstLabel.frame = CGRect(x: 0, y: 0, width: bounds.width, height: lineHeight)
        secondLabel.frame = CGRect(x: 0, y: lineHeight, width: bounds.width, height: lineHeight)
    }

    private static func split(text: String, font: UIFont) -> [String] {
        let ns = text as NSString
        guard ns.length > 0 else { return [] }
        let attr = NSAttributedString(string: text, attributes: [.font: font])
        let typesetter = CTTypesetterCreateWithAttributedString(attr)
        let first = CTTypesetterSuggestLineBreak(typesetter, 0, 68)
        guard first > 0, first < ns.length else { return [text] }
        let head = ns.substring(to: first).trimmingCharacters(in: .whitespaces)
        let tail = ns.substring(from: first).trimmingCharacters(in: .whitespaces)
        return [head, tail]
    }
}

// MARK: - 动态骨架（BiliDynamicSkeleton 的 UIKit 版）

/// 头行（38 圆 + 110×14 / 150×12 两条）+ 280×16 标题 + 16:9 封面块。
final class DynamicSkeletonView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.background

        let circle = SkeletonBlockView(cornerRadius: 18)
        let bar1 = SkeletonBlockView(cornerRadius: 4)
        let bar2 = SkeletonBlockView(cornerRadius: 4)
        let titleBar = SkeletonBlockView(cornerRadius: 4)
        let cover = SkeletonBlockView(cornerRadius: 6)

        let barStack = UIStackView(arrangedSubviews: [bar1, bar2])
        barStack.axis = .vertical
        barStack.alignment = .leading
        barStack.spacing = 6
        barStack.translatesAutoresizingMaskIntoConstraints = false

        let head = UIStackView(arrangedSubviews: [circle, barStack, UIView()])
        head.axis = .horizontal
        head.alignment = .center
        head.spacing = 14
        head.translatesAutoresizingMaskIntoConstraints = false

        addSubview(head)
        addSubview(titleBar)
        addSubview(cover)

        NSLayoutConstraint.activate([
            circle.widthAnchor.constraint(equalToConstant: 38),
            circle.heightAnchor.constraint(equalToConstant: 38),
            bar1.widthAnchor.constraint(equalToConstant: 110),
            bar1.heightAnchor.constraint(equalToConstant: 14),
            bar2.widthAnchor.constraint(equalToConstant: 150),
            bar2.heightAnchor.constraint(equalToConstant: 12),

            head.topAnchor.constraint(equalTo: topAnchor, constant: 17),
            head.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            head.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            head.heightAnchor.constraint(equalToConstant: 38),

            titleBar.topAnchor.constraint(equalTo: head.bottomAnchor, constant: 12),
            titleBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            titleBar.widthAnchor.constraint(equalToConstant: 280),
            titleBar.heightAnchor.constraint(equalToConstant: 16),

            cover.topAnchor.constraint(equalTo: titleBar.bottomAnchor, constant: 12),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 9.0 / 16.0),
            cover.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 窗口层双击（MobileDoubleTapWindowBridge 的 UIKit 版）

/// 把系统双击识别器装到窗口上：不吞触摸，只在「上一次单击登记还在、位置吻合」时叠加双击反馈。
@MainActor
final class DynamicDoubleTapBridge: NSObject, UIGestureRecognizerDelegate {
    private weak var attachedWindow: UIWindow?
    private var recognizer: UITapGestureRecognizer?

    func attach(to window: UIWindow?) {
        guard let window, attachedWindow !== window || recognizer == nil else { return }
        detach()
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        tap.numberOfTapsRequired = 2
        tap.cancelsTouchesInView = false
        tap.delaysTouchesEnded = false
        tap.delegate = self
        window.addGestureRecognizer(tap)
        recognizer = tap
        attachedWindow = window
    }

    func detach() {
        if let recognizer {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
        recognizer = nil
        attachedWindow = nil
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let window = recognizer.view else { return }
        _ = MobileDoubleTapCoordinator.shared.handleDoubleTap(at: recognizer.location(in: window))
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

// MARK: - 小工具

extension UIView {
    /// 包一层内边距容器。
    func dynamicPadded(_ insets: UIEdgeInsets) -> UIView {
        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addFilling(self, insets: insets)
        return wrapper
    }
}

/// 小徽章（封面时长 / 置顶）。
final class DynamicBadgeView: UIView {
    init(
        text: String,
        font: UIFont,
        textColor: UIColor,
        background: UIColor,
        cornerRadius: CGFloat,
        horizontalPadding: CGFloat,
        verticalPadding: CGFloat = 0,
        height: CGFloat? = nil
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = background
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        let label = UILabel(text: text, font: font, color: textColor)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontalPadding),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontalPadding),
        ])
        if let height {
            label.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
            heightAnchor.constraint(equalToConstant: height).isActive = true
        } else {
            label.topAnchor.constraint(equalTo: topAnchor, constant: verticalPadding).isActive = true
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -verticalPadding).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
