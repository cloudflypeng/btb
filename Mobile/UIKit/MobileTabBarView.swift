import UIKit

/// 悬浮玻璃 Tab 条（UIKit 版）：胶囊高 56、左右 20、底边距安全区 14；
/// 系统模糊材质 + 白 55% / 黑 40% 覆色；选中项粉字 + 58×34 圆角 10 高亮块；
/// 隐藏时向下滑出并淡出（spring 0.34 / 0.86）。
final class MobileTabBarView: UIView {

    var onSelect: ((MobileTab) -> Void)?

    var selectedTab: MobileTab = .home {
        didSet { if oldValue != selectedTab { updateSelection(animated: true) } }
    }

    var badge: Int = 0 {
        didSet { if oldValue != badge { updateBadge() } }
    }

    /// 由滚动/推入页控制：true 时滑出屏幕并停掉点击。
    var isHiddenBar = false {
        didSet {
            guard oldValue != isHiddenBar else { return }
            applyHidden(animated: true)
        }
    }

    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private let tintView = UIView()
    private let stack = UIStackView()
    private var items: [MobileTab: MobileTabItemView] = [:]
    private let order: [MobileTab] = MobileTab.allCases
    private var bottomConstraint: NSLayoutConstraint!

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        // 胶囊：圆角 28 + 阴影 + 裁剪。
        layer.cornerRadius = 28
        layer.cornerCurve = .continuous
        layer.shadowColor = AppleUI.Shadow.glass.color.cgColor
        layer.shadowRadius = AppleUI.Shadow.glass.radius
        layer.shadowOffset = CGSize(width: 0, height: AppleUI.Shadow.glass.y)
        layer.shadowOpacity = 1

        // 模糊层放在一个被裁剪的容器里，避免把阴影一起剪掉。
        let clip = UIView()
        clip.translatesAutoresizingMaskIntoConstraints = false
        clip.layer.cornerRadius = 28
        clip.layer.cornerCurve = .continuous
        clip.clipsToBounds = true
        addSubview(clip)
        NSLayoutConstraint.activate([
            clip.topAnchor.constraint(equalTo: topAnchor),
            clip.leadingAnchor.constraint(equalTo: leadingAnchor),
            clip.trailingAnchor.constraint(equalTo: trailingAnchor),
            clip.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        blurView.translatesAutoresizingMaskIntoConstraints = false
        clip.addSubview(blurView)
        NSLayoutConstraint.activate([
            blurView.topAnchor.constraint(equalTo: clip.topAnchor),
            blurView.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: clip.trailingAnchor),
            blurView.bottomAnchor.constraint(equalTo: clip.bottomAnchor),
        ])

        tintView.translatesAutoresizingMaskIntoConstraints = false
        tintView.backgroundColor = AppleUI.glass
        tintView.isUserInteractionEnabled = false
        clip.addSubview(tintView)
        NSLayoutConstraint.activate([
            tintView.topAnchor.constraint(equalTo: clip.topAnchor),
            tintView.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            tintView.trailingAnchor.constraint(equalTo: clip.trailingAnchor),
            tintView.bottomAnchor.constraint(equalTo: clip.bottomAnchor),
        ])

        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        for (index, tab) in order.enumerated() {
            let item = MobileTabItemView(tab: tab)
            item.onTap = { [weak self] in self?.onSelect?(tab) }
            item.accessibilityLabel = "\(tab.title)，标签页，\(index + 1)/\(order.count)"
            items[tab] = item
            stack.addArrangedSubview(item)
        }
        updateSelection(animated: false)
        updateBadge()
        updateTint()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 挂在父视图上：左右 20、高 56、底边 = 安全区底 - 14。
    func install(in parent: UIView, safeBottom: NSLayoutYAxisAnchor) {
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: AppleUI.Metric.tabBarSide),
            trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -AppleUI.Metric.tabBarSide),
            heightAnchor.constraint(equalToConstant: AppleUI.Metric.tabBarH),
            bottomAnchor.constraint(equalTo: safeBottom, constant: -AppleUI.Metric.tabBarBottom),
        ])
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateTint()
        layer.shadowColor = AppleUI.Shadow.glass.color.cgColor
    }

    private func updateTint() {
        tintView.backgroundColor = AppleUI.glass
    }

    private func updateSelection(animated: Bool) {
        for (tab, item) in items {
            let selected = tab == selectedTab
            item.setSelected(selected, animated: animated && !UIAccessibility.isReduceMotionEnabled)
            item.accessibilityTraits = selected ? [.button, .selected] : [.button]
        }
    }

    private func updateBadge() {
        items[.messages]?.setBadge(badge)
    }

    private func applyHidden(animated: Bool) {
        let transform = isHiddenBar
            ? CGAffineTransform(translationX: 0, y: AppleUI.Metric.tabBarH + AppleUI.Metric.tabBarBottom + 24)
            : .identity
        isUserInteractionEnabled = !isHiddenBar
        accessibilityElementsHidden = isHiddenBar
        let changes = {
            self.transform = transform
            self.alpha = self.isHiddenBar ? 0 : 1
        }
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            changes()
            return
        }
        UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            changes()
        }
    }
}

/// 单个 Tab 项：图标（25×25 容器）+ 11pt 标签；选中时背后垫 58×34 高亮块。
private final class MobileTabItemView: UIControl {
    let tab: MobileTab
    var onTap: (() -> Void)?

    private let highlight = UIView()
    private let iconView = UIImageView()
    private let label = UILabel()
    private let badgeLabel = UILabel()
    private var selectedState = false

    init(tab: MobileTab) {
        self.tab = tab
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        highlight.translatesAutoresizingMaskIntoConstraints = false
        highlight.layer.cornerRadius = AppleUI.Radius.selection
        highlight.layer.cornerCurve = .continuous
        highlight.backgroundColor = AppleUI.selectionFill
        highlight.alpha = 0
        addSubview(highlight)

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        label.text = tab.title
        label.font = AppleUI.font(AppleUI.Typeface.tabLabel)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        badgeLabel.font = .systemFont(ofSize: 9, weight: .bold)
        badgeLabel.textColor = .white
        badgeLabel.textAlignment = .center
        badgeLabel.backgroundColor = AppleUI.accent
        badgeLabel.layer.cornerRadius = 7
        badgeLabel.layer.masksToBounds = true
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.isHidden = true
        addSubview(badgeLabel)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            iconView.widthAnchor.constraint(equalToConstant: 25),
            iconView.heightAnchor.constraint(equalToConstant: 25),

            highlight.centerXAnchor.constraint(equalTo: centerXAnchor),
            highlight.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            highlight.widthAnchor.constraint(equalToConstant: AppleUI.Metric.selectionW),
            highlight.heightAnchor.constraint(equalToConstant: AppleUI.Metric.selectionH),

            label.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 2),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),

            badgeLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: -6),
            badgeLabel.topAnchor.constraint(equalTo: iconView.topAnchor, constant: -4),
            badgeLabel.heightAnchor.constraint(equalToConstant: 14),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 14),
        ])

        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        addTarget(self, action: #selector(pressDown), for: .touchDown)
        addTarget(self, action: #selector(pressUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.85 : 1 }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event)
    }

    func setSelected(_ selected: Bool, animated: Bool) {
        selectedState = selected
        let name = selected ? (tab.filledSymbol ?? tab.symbol) : tab.symbol
        if let name {
            let config = UIImage.SymbolConfiguration(pointSize: 21, weight: .regular)
            iconView.image = UIImage(systemName: name, withConfiguration: config)
        }
        let color = selected ? AppleUI.accent : AppleUI.label3
        iconView.tintColor = color
        label.textColor = color
        label.font = selected
            ? UIFont.systemFont(ofSize: AppleUI.Typeface.tabLabel.size, weight: .semibold)
            : AppleUI.font(AppleUI.Typeface.tabLabel)
        let change = { self.highlight.alpha = selected ? 1 : 0 }
        if animated {
            UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: change)
        } else {
            change()
        }
    }

    func setBadge(_ count: Int) {
        badgeLabel.isHidden = count <= 0
        badgeLabel.text = count > 99 ? "99+" : "\(count)"
        badgeLabel.sizeToFit()
    }

    @objc private func tapped() { onTap?() }
    @objc private func pressDown() { alpha = 0.85 }
    @objc private func pressUp() { alpha = 1 }
}
