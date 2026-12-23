import UIKit

// MARK: - 渐变小工具（直播卡片遮罩 / 播放器底部 / 醒目留言）

/// 以 `CAGradientLayer` 作底层图层的渐变视图；不接收触摸。
final class LiveGradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private var gradientLayer: CAGradientLayer { layer as! CAGradientLayer }

    init(colors: [UIColor], locations: [NSNumber]? = nil, start: CGPoint, end: CGPoint) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        gradientLayer.colors = colors.map(\.cgColor)
        gradientLayer.locations = locations
        gradientLayer.startPoint = start
        gradientLayer.endPoint = end
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 圆形图标按钮（播放 / 全屏 / 分享）

/// 圆形图标按钮：视觉圆直径 `visualSize`，热区扩到 ≥44×44（`point(inside:)`）。
final class LiveIconButton: ActionControl {
    private let visual = UIView()
    private let glyph = UIImageView()
    private let visualSize: CGFloat

    init(
        symbol: String,
        pointSize: CGFloat = 14,
        weight: UIImage.SymbolWeight = .semibold,
        visualSize: CGFloat = 32,
        background: UIColor = UIColor.black.withAlphaComponent(0.35),
        tint: UIColor = .white,
        accessibilityLabel: String? = nil,
        onTap: (() -> Void)? = nil
    ) {
        self.visualSize = visualSize
        super.init(pressScale: 0.94, haptic: true, onTap: onTap)

        visual.translatesAutoresizingMaskIntoConstraints = false
        visual.isUserInteractionEnabled = false
        visual.backgroundColor = background
        visual.layer.cornerRadius = visualSize / 2
        addFilling(visual)

        glyph.contentMode = .scaleAspectFit
        glyph.tintColor = tint
        glyph.translatesAutoresizingMaskIntoConstraints = false
        glyph.isUserInteractionEnabled = false
        visual.addSubview(glyph)
        NSLayoutConstraint.activate([
            glyph.centerXAnchor.constraint(equalTo: visual.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: visual.centerYAnchor),
            widthAnchor.constraint(equalToConstant: visualSize),
            heightAnchor.constraint(equalToConstant: visualSize),
        ])
        setSymbol(symbol, pointSize: pointSize, weight: weight)
        isAccessibilityElement = true
        self.accessibilityLabel = accessibilityLabel
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSymbol(_ name: String, pointSize: CGFloat = 14, weight: UIImage.SymbolWeight = .semibold) {
        glyph.image = UIImage(
            systemName: name,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        )
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let width = max(bounds.width, 44)
        let height = max(bounds.height, 44)
        return CGRect(
            x: bounds.midX - width / 2,
            y: bounds.midY - height / 2,
            width: width,
            height: height
        ).contains(point)
    }
}

// MARK: - 胶囊文字按钮（关注 / 重试）

/// 胶囊文字按钮：视觉高 `visualHeight`、左右内边 `horizontalPadding`，热区扩到 ≥44×44。
final class LiveTextButton: ActionControl {
    private let label = UILabel()
    private let backgroundView = UIView()
    private let visualHeight: CGFloat

    init(
        title: String,
        font: UIFont,
        titleColor: UIColor,
        background: UIColor,
        visualHeight: CGFloat = 28,
        horizontalPadding: CGFloat = 14,
        accessibilityLabel: String? = nil,
        onTap: (() -> Void)? = nil
    ) {
        self.visualHeight = visualHeight
        super.init(pressScale: 0.96, haptic: true, onTap: onTap)

        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        backgroundView.isUserInteractionEnabled = false
        backgroundView.backgroundColor = background
        backgroundView.layer.cornerRadius = visualHeight / 2
        addFilling(backgroundView)

        label.text = title
        label.font = font
        label.textColor = titleColor
        label.translatesAutoresizingMaskIntoConstraints = false
        label.isUserInteractionEnabled = false
        backgroundView.addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: visualHeight),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontalPadding),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontalPadding),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        self.accessibilityLabel = accessibilityLabel ?? title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(title: String, titleColor: UIColor, background: UIColor) {
        label.text = title
        label.textColor = titleColor
        backgroundView.backgroundColor = background
        accessibilityLabel = title
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let width = max(bounds.width, 44)
        let height = max(bounds.height, 44)
        return CGRect(
            x: bounds.midX - width / 2,
            y: bounds.midY - height / 2,
            width: width,
            height: height
        ).contains(point)
    }
}

/// 播放器清晰度菜单按钮：视觉高 26，热区扩到 44。
final class LiveMenuButton: UIButton {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let width = max(bounds.width, 44)
        let height = max(bounds.height, 44)
        return CGRect(
            x: bounds.midX - width / 2,
            y: bounds.midY - height / 2,
            width: width,
            height: height
        ).contains(point)
    }
}

/// 全宽胶囊按钮（底栏未登录态）：热区纵向扩到 44。
final class LiveWideCapsuleButton: ActionControl {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let height = max(bounds.height, 44)
        return CGRect(
            x: bounds.minX,
            y: bounds.midY - height / 2,
            width: bounds.width,
            height: height
        ).contains(point)
    }
}

// MARK: - 富文本小工具

/// 把若干 (文本, 字体, 颜色) 拼成一段富文本（聊天行里的用户名 + 正文）。
func liveAttributedText(_ parts: [(String, UIFont, UIColor)]) -> NSAttributedString {
    let result = NSMutableAttributedString()
    for part in parts {
        result.append(NSAttributedString(
            string: part.0,
            attributes: [.font: part.1, .foregroundColor: part.2]
        ))
    }
    return result
}
