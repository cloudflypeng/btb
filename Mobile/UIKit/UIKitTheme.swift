import UIKit

// MARK: - 颜色工具

extension UIColor {
    /// `0xRRGGBB`。
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// 浅色 / 深色两个值，跟系统外观即时切换。
    static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { trait in
            trait.userInterfaceStyle == .dark ? dark : light
        }
    }

    static func dynamic(light: UInt32, lightAlpha: CGFloat = 1, dark: UInt32, darkAlpha: CGFloat = 1) -> UIColor {
        .dynamic(
            light: UIColor(hex: light, alpha: lightAlpha),
            dark: UIColor(hex: dark, alpha: darkAlpha)
        )
    }
}

// MARK: - 苹果风格主题 token（UIKit 版）

/// 与 `Mobile/BiliAppleTheme.swift`（SwiftUI 版）同一套数值：浅色 / 深色动态色、
/// 圆角、阴影、间距、七级字阶。UIKit 视图直接取这里的颜色和字体。
enum AppleUI {

    // MARK: 颜色（动态）

    static let bg = UIColor.dynamic(light: 0xFFFFFF, dark: 0x000000)
    static let bgGrouped = UIColor.dynamic(light: 0xF2F2F7, dark: 0x1C1C1E)
    static let card = UIColor.dynamic(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let cardInset = UIColor.dynamic(light: 0xF2F2F7, dark: 0x2C2C2E)
    static let sep = UIColor.dynamic(
        light: UIColor(hex: 0x3C3C43, alpha: 0.18),
        dark: UIColor(hex: 0x545458, alpha: 0.50)
    )
    static let label = UIColor.dynamic(light: 0x000000, dark: 0xFFFFFF)
    static let label2 = UIColor.dynamic(
        light: UIColor(hex: 0x3C3C43, alpha: 0.90),
        dark: UIColor(hex: 0xEBEBF5, alpha: 0.62)
    )
    static let label3 = UIColor.dynamic(
        light: UIColor(hex: 0x3C3C43, alpha: 0.60),
        dark: UIColor(hex: 0xEBEBF5, alpha: 0.32)
    )
    static let label4 = UIColor.dynamic(
        light: UIColor(hex: 0x3C3C43, alpha: 0.30),
        dark: UIColor(hex: 0xEBEBF5, alpha: 0.18)
    )
    static let accent = UIColor(hex: 0xFB7299)
    static let accentSoft = UIColor.dynamic(light: 0xFFECF1, dark: 0x3B2329)
    static let systemBlue = UIColor(hex: 0x007AFF)
    static let glass = UIColor.dynamic(
        light: UIColor.white.withAlphaComponent(0.55),
        dark: UIColor.black.withAlphaComponent(0.40)
    )
    static let selectionFill = UIColor.dynamic(
        light: UIColor(hex: 0xFB7299, alpha: 0.08),
        dark: UIColor.white.withAlphaComponent(0.12)
    )

    // MARK: 设计角色色（首页 / 货架 / 列表通用）

    /// 页面角色色：背景 / 次级面 / 三级面 / 三级文字 / 品牌 / 链接 / 发丝线。
    /// 全部走 `UIColor(dynamicProvider:)` 的浅色 / 深色两套。
    enum Role {
        /// 背景 #FFFFFF / #0F0F0F
        static let background = UIColor.dynamic(light: 0xFFFFFF, dark: 0x0F0F0F)
        /// 次级面 #F2F2F2 / #1C1C1E
        static let surface2 = UIColor.dynamic(light: 0xF2F2F2, dark: 0x1C1C1E)
        /// 三级面 #E9E9EC / #2C2C2E
        static let surface3 = UIColor.dynamic(light: 0xE9E9EC, dark: 0x2C2C2E)
        /// 主文字 #0F0F0F / #FFFFFF
        static let textPrimary = UIColor.dynamic(light: 0x0F0F0F, dark: 0xFFFFFF)
        /// 次文字 #6B6B70 / #9A9AA0
        static let textSecondary = UIColor.dynamic(light: 0x6B6B70, dark: 0x9A9AA0)
        /// 三级文字 #9A9AA0 / #6E6E73
        static let textTertiary = UIColor.dynamic(light: 0x9A9AA0, dark: 0x6E6E73)
        /// 品牌粉 #D9002B / #FF5C7A
        static let brand = UIColor.dynamic(light: 0xD9002B, dark: 0xFF5C7A)
        /// 品牌底上的文字（浅色用白、深色用近黑）
        static let onBrand = UIColor.dynamic(light: 0xFFFFFF, dark: 0x0F0F0F)
        /// 链接蓝 #007AFF / #0A84FF
        static let link = UIColor.dynamic(light: 0x007AFF, dark: 0x0A84FF)
        /// 发丝线 #E3E3E6 / #2A2A2C
        static let hairline = UIColor.dynamic(light: 0xE3E3E6, dark: 0x2A2A2C)
    }

    // MARK: 圆角

    enum Radius {
        static let card: CGFloat = 12
        static let thumb: CGFloat = 8
        static let tile: CGFloat = 12
        static let group: CGFloat = 10
        static let searchBar: CGFloat = 10
        static let capsule: CGFloat = 28
        static let selection: CGFloat = 10
    }

    // MARK: 阴影（只用一层）

    struct ShadowSpec {
        let color: UIColor
        let radius: CGFloat
        let y: CGFloat
    }

    enum Shadow {
        static let card = ShadowSpec(color: UIColor.black.withAlphaComponent(0.06), radius: 8, y: 2)
        static let hero = ShadowSpec(color: UIColor.black.withAlphaComponent(0.08), radius: 14, y: 4)
        static let glass = ShadowSpec(color: UIColor.black.withAlphaComponent(0.10), radius: 12, y: 2)
    }

    // MARK: 字阶（七级）

    struct TypeSpec {
        let size: CGFloat
        let weight: UIFont.Weight
        let textStyle: UIFont.TextStyle
        let lineHeight: CGFloat
    }

    enum Typeface {
        static let heroTitle = TypeSpec(size: 24, weight: .bold, textStyle: .largeTitle, lineHeight: 30)
        static let sectionTitle = TypeSpec(size: 20, weight: .bold, textStyle: .title2, lineHeight: 25)
        static let cardTitle = TypeSpec(size: 17, weight: .medium, textStyle: .body, lineHeight: 22)
        static let body = TypeSpec(size: 15, weight: .regular, textStyle: .body, lineHeight: 20)
        static let caption = TypeSpec(size: 13, weight: .regular, textStyle: .footnote, lineHeight: 18)
        static let meta = TypeSpec(size: 12, weight: .regular, textStyle: .caption1, lineHeight: 16)
        static let tabLabel = TypeSpec(size: 11, weight: .medium, textStyle: .caption2, lineHeight: 13)
    }

    /// 用字阶取 `UIFont`：跟随系统字号，封顶 `.xxLarge`；`numeric` 走等宽数字。
    static func font(_ spec: TypeSpec, numeric: Bool = false) -> UIFont {
        let scaled = UIFontMetrics(forTextStyle: spec.textStyle).scaledFont(
            for: baseFont(size: spec.size, weight: spec.weight, numeric: numeric),
            compatibleWith: UITraitCollection.current
        )
        let cap = UIFontMetrics(forTextStyle: spec.textStyle).scaledFont(
            for: baseFont(size: spec.size, weight: spec.weight, numeric: numeric),
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraExtraLarge)
        )
        let font = scaled.pointSize > cap.pointSize ? cap : scaled
        return font
    }

    /// 系统字体 + 等宽数字。
    static func baseFont(size: CGFloat, weight: UIFont.Weight, numeric: Bool = false) -> UIFont {
        numeric ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : UIFont.systemFont(ofSize: size, weight: weight)
    }

    static func font(size: CGFloat, weight: UIFont.Weight, textStyle: UIFont.TextStyle = .body, numeric: Bool = false) -> UIFont {
        font(TypeSpec(size: size, weight: weight, textStyle: textStyle, lineHeight: size * 1.25), numeric: numeric)
    }

    // MARK: 语义字体（只用系统语义字阶）

    /// 系统语义字体：取 `preferredFont(forTextStyle:)`，可选覆盖字重。
    ///
    /// 不自造字号：所有尺寸都来自系统语义字阶（随动态字体缩放）。
    static func semanticFont(_ style: UIFont.TextStyle, weight: UIFont.Weight? = nil) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        guard let weight else { return base }
        let traits: [UIFontDescriptor.TraitKey: Any] = [.weight: weight]
        let descriptor = base.fontDescriptor.addingAttributes([.traits: traits])
        return UIFont(descriptor: descriptor, size: 0)
    }

    /// 页面常用语义字阶。
    enum Semantic {
        /// hero 标题 22 Bold（.title2）
        static let heroTitle = semanticFont(.title2, weight: .bold)
        /// 分区标题 17 Semibold（.headline）
        static let sectionTitle = semanticFont(.headline, weight: .semibold)
        /// 卡片标题 15 Medium（.subheadline）
        static let cardTitle = semanticFont(.subheadline, weight: .medium)
        /// 链接文字 15（.subheadline）
        static let link = semanticFont(.subheadline)
        /// 副行 / meta 13（.footnote）
        static let meta = semanticFont(.footnote)
        /// 角标 11 Medium（.caption2）
        static let badge = semanticFont(.caption2, weight: .medium)
        /// 正文 17（.body）
        static let body = semanticFont(.body)
    }

    // MARK: 间距与网格

    enum Metric {
        static let pageMargin: CGFloat = 20
        static let cardPadH: CGFloat = 16
        static let cardPadTop: CGFloat = 8
        static let cardPadBottom: CGFloat = 12

        enum Grid {
            static let xs: CGFloat = 4
            static let sm: CGFloat = 8
            static let md: CGFloat = 12
            static let lg: CGFloat = 20
            static let xl: CGFloat = 28
        }

        static let hitArea: CGFloat = 44
        static let cardSpacing: CGFloat = 12
        /// 分区间距 24
        static let sectionGapV: CGFloat = 24
        /// 分区标题下间距 10
        static let sectionTitleGap: CGFloat = 10
        /// 封面圆角 12（continuous）
        static let coverRadius: CGFloat = 12
        /// 货架卡宽 150（16:9 → 高 84）
        static let shelfCardW: CGFloat = 150
        static let shelfCardH: CGFloat = 84
        /// 分区页列表封面宽 168（16:9 → 高 94）
        static let listCoverW: CGFloat = 168
        static let separatorInset: CGFloat = 20
        static let heroWidth: CGFloat = 353
        static let heroTextPadH: CGFloat = 16
        static let heroTextPadV: CGFloat = 12
        static let sectionGap: CGFloat = 20
        static let sectionTitleH: CGFloat = 44
        static let railCardW: CGFloat = 215
        static let railGap: CGFloat = 12
        static let blockGap: CGFloat = 28

        static let tabBarH: CGFloat = 56
        static let tabBarSide: CGFloat = 20
        static let tabBarBottom: CGFloat = 14
        static let contentBottomInset: CGFloat = 56 + 12 + 34
        static let selectionW: CGFloat = 58
        static let selectionH: CGFloat = 34
        static let tabIcon: CGFloat = 25
    }
}

// MARK: - 旧 B 站色板（动态）

enum BiliUI {
    static let pink = UIColor(hex: 0xFB7299)
    static let overlayText = UIColor.white
    static let ink3Light = UIColor(hex: 0x9499A0)
    static let videoBlack = UIColor.black
    static let badgeFill = UIColor.black.withAlphaComponent(0.55)
    static let durationFill = UIColor.black.withAlphaComponent(0.65)

    static let pinkSoft = UIColor.dynamic(light: 0xFFECF1, dark: 0x3B2329)
    static let blue = UIColor.dynamic(light: 0x00AEEC, dark: 0x33B5E8)
    static let blueSoft = UIColor.dynamic(light: 0xE6F7FD, dark: 0x10303C)
    static let ink = UIColor.dynamic(light: 0x18191C, dark: 0xE7E9EB)
    static let ink2 = UIColor.dynamic(light: 0x61666D, dark: 0xA4A9B0)
    static let ink3 = UIColor.dynamic(light: 0x9499A0, dark: 0x7C828A)
    static let line = UIColor.dynamic(light: 0xE3E5E7, dark: 0x2A2C30)
    static let fieldBorder = UIColor.dynamic(light: 0xC9CCD2, dark: 0x34373C)
    static let canvas = UIColor.dynamic(light: 0xFFFFFF, dark: 0x17181A)
    static let canvasAlt = UIColor.dynamic(light: 0xF4F5F6, dark: 0x101113)
    static let entryFill = UIColor.dynamic(light: 0xF7F8F9, dark: 0x232528)
    static let skeletonFill = UIColor.dynamic(light: 0xD1D1D6, dark: 0x3A3A3C)
}

// MARK: - 旧 AppTheme（动态）

enum AppThemeUI {
    static let brand = UIColor(hex: 0xFF0033)
    static let accent = UIColor(hex: 0x3EA6FF)
    static let background = UIColor.dynamic(light: 0xFFFFFF, dark: 0x0F0F0F)
    static let surface = UIColor.dynamic(light: 0xF2F2F2, dark: 0x212121)
    static let chip = UIColor.dynamic(light: 0xF2F2F2, dark: 0x272727)
    static let text = UIColor.dynamic(light: 0x0F0F0F, dark: 0xFFFFFF)
    static let secondary = UIColor.dynamic(light: 0x606060, dark: 0xAAAAAA)
    static let tertiary = UIColor.dynamic(light: 0x909090, dark: 0x717171)
    static let divider = UIColor.dynamic(
        light: UIColor.black.withAlphaComponent(0.10),
        dark: UIColor.white.withAlphaComponent(0.10)
    )
    static let brandText = UIColor.dynamic(light: 0xD9002B, dark: 0xFF5C7A)
    static let selected = UIColor.dynamic(light: 0x0F0F0F, dark: 0xFFFFFF)
    static let selectedText = UIColor.dynamic(light: 0xFFFFFF, dark: 0x0F0F0F)
    static let placeholder = UIColor.dynamic(light: 0x666666, dark: 0x9A9A9A)
    static let surfaceHover = UIColor.dynamic(light: 0xE5E5E5, dark: 0x303030)
    static let field = UIColor.dynamic(light: 0xFFFFFF, dark: 0x121212)
}

// MARK: - 小型布局工具

extension UIView {
    /// 把子视图钉满（可选内边距）。
    func addFilling(_ child: UIView, insets: UIEdgeInsets = .zero) {
        child.translatesAutoresizingMaskIntoConstraints = false
        addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            child.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            child.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
            child.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom),
        ])
    }
}

extension UILabel {
    convenience init(
        text: String? = nil,
        font: UIFont,
        color: UIColor,
        lines: Int = 1,
        alignment: NSTextAlignment = .left
    ) {
        self.init(frame: .zero)
        self.text = text
        self.font = font
        self.textColor = color
        self.numberOfLines = lines
        self.textAlignment = alignment
        self.translatesAutoresizingMaskIntoConstraints = false
    }
}

extension UIButton {
    /// 无高亮压暗（与 SwiftUI `.plain` 一致）：只在按下时降到 0.85。
    func applyPlainPressFeedback() {
        addAction(UIAction { [weak self] _ in
            UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self?.alpha = 0.85
            }
        }, for: .touchDown)
        addAction(UIAction { [weak self] _ in
            UIView.animate(withDuration: 0.18, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self?.alpha = 1
            }
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }
}

// MARK: - 观察（@Observable 模型在 UIKit 里刷新）

/// `withObservationTracking` 是一次性的：触发后要重新挂。
/// 用法：
/// ```
/// observeModel { self.read() } onChange: { [weak self] in self?.apply() }
/// ```
@MainActor
func observeModel(_ read: @escaping () -> Void, onChange: @escaping () -> Void) {
    withObservationTracking(read, onChange: {
        Task { @MainActor in onChange() }
    })
}
