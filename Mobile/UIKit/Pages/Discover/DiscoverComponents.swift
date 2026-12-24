import UIKit

// MARK: - 按压反馈（DiscoverPressStyle 的 UIKit 版）

/// 发现页卡片 / 列表行按压反馈（§1.4）：按下时在内容上叠一层高亮
/// （浅色 4% 黑 / 深色 6% 白），不改透明度。
class DiscoverPressControl: UIControl {
    var onTap: (() -> Void)?
    private let highlightView = UIView()

    init(cornerRadius: CGFloat, onTap: (() -> Void)? = nil) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        highlightView.translatesAutoresizingMaskIntoConstraints = false
        highlightView.isUserInteractionEnabled = false
        highlightView.isHidden = true
        highlightView.backgroundColor = UIColor.dynamic(
            light: UIColor.black.withAlphaComponent(0.04),
            dark: UIColor.white.withAlphaComponent(0.06)
        )
        highlightView.layer.cornerRadius = cornerRadius
        highlightView.layer.cornerCurve = .continuous
        addFilling(highlightView)

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTap() {
        onTap?()
    }

    /// 子视图（图片、标签、栈）不抢触摸。
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }

    override var isHighlighted: Bool {
        didSet { highlightView.isHidden = !isHighlighted }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bringSubviewToFront(highlightView)
    }
}

// MARK: - 顶栏搜索入口（§5：高 46 顶栏内的搜索条，与首页同款单层圆角 10）

/// 发现页顶部搜索入口：系统 `UISearchBar`（minimal 样式）+ 占位文案，整条可点进搜索页。
final class DiscoverSearchBarView: UIView {
    private var onTap: (() -> Void)?

    init(placeholder: String = "搜索视频、番剧或up主", onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.cardInset
        layer.cornerRadius = AppleUI.Radius.searchBar
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let bar = UISearchBar()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.searchBarStyle = .minimal
        bar.placeholder = placeholder
        bar.searchTextField.backgroundColor = .clear
        bar.searchTextField.borderStyle = .none
        bar.searchTextField.textColor = .label
        bar.searchTextField.leftView?.tintColor = .secondaryLabel
        bar.isUserInteractionEnabled = false
        bar.backgroundImage = UIImage()
        bar.setPositionAdjustment(UIOffset(horizontal: -12, vertical: 0), for: .search)
        bar.searchTextPositionAdjustment = UIOffset(horizontal: 6, vertical: 0)
        addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.topAnchor.constraint(equalTo: topAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)

        isAccessibilityElement = true
        accessibilityLabel = "搜索"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTap() {
        onTap?()
    }
}

// MARK: - 主入口卡（§5，2 列、间距 8、高 92、圆角 8、内距 12/14）

/// 发现页主入口卡：图标 26 → 底部标题 15 semibold + 副标题 meta。
final class DiscoverEntryCardView: DiscoverPressControl {
    init(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: UIColor,
        background: UIColor,
        onTap: @escaping () -> Void
    ) {
        super.init(cornerRadius: 8, onTap: onTap)
        backgroundColor = background
        heightAnchor.constraint(equalToConstant: 92).isActive = true

        let icon = UIImageView(image: UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .regular)
        ))
        icon.tintColor = tint
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.isUserInteractionEnabled = false
        addSubview(icon)

        let titleLabel = UILabel(
            text: title,
            font: AppleUI.font(size: 15, weight: .semibold),
            color: BiliUI.ink
        )
        titleLabel.isUserInteractionEnabled = false
        let subtitleLabel = UILabel.bili(subtitle, .meta, color: BiliUI.ink2)
        subtitleLabel.isUserInteractionEnabled = false
        addSubview(titleLabel)
        addSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            icon.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            icon.widthAnchor.constraint(equalToConstant: 30),
            icon.heightAnchor.constraint(equalToConstant: 30),

            subtitleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            subtitleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            titleLabel.bottomAnchor.constraint(equalTo: subtitleLabel.topAnchor),
        ])
        let iconClearance = titleLabel.topAnchor.constraint(greaterThanOrEqualTo: icon.bottomAnchor, constant: 4)
        iconClearance.priority = UILayoutPriority(750)
        iconClearance.isActive = true

        isAccessibilityElement = true
        accessibilityLabel = "\(title)，\(subtitle)"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 入口列表行（§5，行高 54、canvasAlt 圆角 8 卡片）

/// 发现页入口行：图标 24（宽 26）+ 标题 bodyMedium + 副标题 meta + chevron。
final class DiscoverEntryRowView: DiscoverPressControl {
    init(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: UIColor,
        onTap: @escaping () -> Void
    ) {
        super.init(cornerRadius: 0, onTap: onTap)
        heightAnchor.constraint(equalToConstant: 54).isActive = true

        let icon = UIImageView(image: UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .regular)
        ))
        icon.tintColor = tint
        icon.contentMode = .scaleAspectFit
        icon.isUserInteractionEnabled = false

        let titleLabel = UILabel.bili(title, .bodyMedium, color: BiliUI.ink)
        titleLabel.isUserInteractionEnabled = false
        let subtitleLabel = UILabel.bili(subtitle, .meta, color: BiliUI.ink3)
        subtitleLabel.isUserInteractionEnabled = false

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.isUserInteractionEnabled = false

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        ))
        chevron.tintColor = BiliUI.ink3
        chevron.contentMode = .scaleAspectFit
        chevron.isUserInteractionEnabled = false

        for subview in [icon, textStack, chevron] as [UIView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 26),
            icon.heightAnchor.constraint(equalToConstant: 26),

            textStack.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),

            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = "\(title)，\(subtitle)"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 小工具

/// 左缩进 0.5pt 分隔线（`Rectangle().fill(line).frame(height: 0.5).padding(.leading, inset)`）。
func discoverHairline(leading: CGFloat, color: UIColor = BiliUI.line) -> UIView {
    let container = UIView()
    container.translatesAutoresizingMaskIntoConstraints = false
    container.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
    let line = UIView()
    line.translatesAutoresizingMaskIntoConstraints = false
    line.backgroundColor = color
    container.addSubview(line)
    NSLayoutConstraint.activate([
        line.topAnchor.constraint(equalTo: container.topAnchor),
        line.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: leading),
        line.trailingAnchor.constraint(equalTo: container.trailingAnchor),
    ])
    return container
}

/// 竖向滚动视图（隐藏指示条、可回弹）。
func discoverScrollView() -> UIScrollView {
    let scroll = UIScrollView()
    scroll.translatesAutoresizingMaskIntoConstraints = false
    scroll.showsVerticalScrollIndicator = false
    scroll.showsHorizontalScrollIndicator = false
    scroll.alwaysBounceVertical = true
    scroll.backgroundColor = .clear
    return scroll
}

/// 把内容钉进滚动视图（宽度 = 可视宽 - 两侧内边距）。
func discoverPinScrollContent(
    _ content: UIView,
    in scrollView: UIScrollView,
    horizontalInset: CGFloat = 0,
    topInset: CGFloat = 0,
    bottomInset: CGFloat = 0
) {
    content.translatesAutoresizingMaskIntoConstraints = false
    scrollView.addSubview(content)
    NSLayoutConstraint.activate([
        content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: topInset),
        content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: horizontalInset),
        content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -horizontalInset),
        content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -bottomInset),
        content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -horizontalInset * 2),
    ])
}

// MARK: - 弹幕图标（BiliDanmakuIcon 的 UIKit 版）

/// 弹幕小图标：圆角框 + 小尾 + 两横线，按 24pt 网格缩放描边。
final class DiscoverDanmakuIconView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        let s = min(bounds.width, bounds.height) / 24
        guard s > 0 else { return }
        let color = tintColor ?? .white
        color.setStroke()

        let box = UIBezierPath(
            roundedRect: CGRect(x: (24 - 18) / 2 * s, y: (24 - 12.4) / 2 * s - 1.1 * s, width: 18 * s, height: 12.4 * s),
            cornerRadius: 3 * s
        )
        box.lineWidth = 1.8 * s
        box.stroke()

        let lines = UIBezierPath()
        lines.lineWidth = 1.8 * s
        lines.lineCapStyle = .round
        lines.lineJoinStyle = .round
        lines.move(to: CGPoint(x: 7.2 * s, y: 16.7 * s))
        lines.addLine(to: CGPoint(x: 7.2 * s, y: 20.4 * s))
        lines.addLine(to: CGPoint(x: 10.6 * s, y: 16.7 * s))
        lines.move(to: CGPoint(x: 7.6 * s, y: 10.2 * s))
        lines.addLine(to: CGPoint(x: 16.4 * s, y: 10.2 * s))
        lines.move(to: CGPoint(x: 7.6 * s, y: 13.0 * s))
        lines.addLine(to: CGPoint(x: 13.4 * s, y: 13.0 * s))
        lines.stroke()
    }

    override var tintColor: UIColor! {
        didSet { setNeedsDisplay() }
    }
}
