import UIKit

/// 番剧页通用字体 / 图标 / 标签小工具（数值与 SwiftUI 源一致）。
enum AnimeStyle {
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular, numeric: Bool = false) -> UIFont {
        AppleUI.font(size: size, weight: weight, numeric: numeric)
    }

    static func label(
        _ text: String? = nil,
        _ size: CGFloat,
        _ weight: UIFont.Weight = .regular,
        color: UIColor,
        lines: Int = 1,
        alignment: NSTextAlignment = .left,
        numeric: Bool = false
    ) -> UILabel {
        UILabel(text: text, font: font(size, weight, numeric: numeric), color: color, lines: lines, alignment: alignment)
    }

    static func symbol(_ name: String, size: CGFloat, weight: UIImage.SymbolWeight = .semibold) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
    }
}

/// 给内容套一圈外边距的容器。
final class AnimeInsetView: UIView {
    init(content: UIView, insets: UIEdgeInsets) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addFilling(content, insets: insets)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 卡片底：surface 填充、圆角 12、0.5 divider 描边（随深浅色切换）。
/// `interactive` 为 false 时只当背景层用（如整卡可点的行）。
final class AnimeCardView: UIView {
    init(cornerRadius: CGFloat = 12, interactive: Bool = true) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = interactive
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateBorder()
    }

    private func updateBorder() {
        layer.borderColor = AppThemeUI.divider.resolvedColor(with: traitCollection).cgColor
    }
}
