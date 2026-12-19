import SwiftUI
import UIKit

/// 苹果风格主题 token（`design-apple-style-theme.md` §1–§4、§8、§9.1）。
///
/// 原则：结构与材质学苹果，强调色与功能学 B 站 —— 唯一强调色仍是 B 站粉 `#FB7299`。
///
/// 旧的 B 站色阶（`Bili.pink / ink / ink2 / ink3 / line / canvas / canvasAlt`）保留在
/// `BiliTheme.swift` 里，没有被替换，方便一版内回退；批 A 只让底栏和本文件覆盖到的
/// 表面用新 token，全 App 换色是批 B 的事。
enum Apple {

    // MARK: - 颜色（浅色）§1.1

    enum Light {
        /// 页面底（纯白，不分组）。
        static let bg = Color(hex: 0xFFFFFF)
        /// 需要分组时的底色（参考图未用）。
        static let bgGrouped = Color(hex: 0xF2F2F7)
        /// 卡片底 = 页面底，靠阴影分层。
        static let card = Color(hex: 0xFFFFFF)
        /// 卡片内浅底（分享磁贴、设置组底）。
        static let cardInset = Color(hex: 0xF2F2F7)
        /// 0.5pt 分隔线。
        static let sep = Color(hex: 0x3C3C43).opacity(0.18)

        /// 主标题。
        static let label = Color(hex: 0x000000)
        /// 正文 / 副标题（`#3C3C43` 90%）。
        static let label2 = Color(hex: 0x3C3C43).opacity(0.90)
        /// 三级文字、chevron、图标（`#3C3C43` 60%）。
        static let label3 = Color(hex: 0x3C3C43).opacity(0.60)
        /// 占位符（`#3C3C43` 30%）。
        static let label4 = Color(hex: 0x3C3C43).opacity(0.30)

        /// B 站粉：全 App 唯一强调色。
        static let accent = Color(hex: 0xFB7299)
        /// 粉底标签。
        static let accentSoft = Color(hex: 0xFFECF1)
        /// 仅用于系统分享磁贴底色。
        static let systemBlue = Color(hex: 0x007AFF)

        /// 玻璃底色：白 55%。
        static let glass = Color.white.opacity(0.55)
        /// 玻璃背景模糊强度 18。
        static let glassBlur: CGFloat = 18
        /// 选中项高亮块：淡粉底（粉 8%）。白 45% 落在白色玻璃上看不见，改用淡粉底。
        static let selectionFill = Color(hex: 0xFB7299).opacity(0.08)
    }

    // MARK: - 颜色（深色）§1.2

    enum Dark {
        static let bg = Color(hex: 0x000000)
        static let bgGrouped = Color(hex: 0x1C1C1E)
        static let card = Color(hex: 0x1C1C1E)
        static let cardInset = Color(hex: 0x2C2C2E)
        static let sep = Color(hex: 0x545458).opacity(0.50)

        static let label = Color.white
        static let label2 = Color(hex: 0xEBEBF5).opacity(0.62)
        static let label3 = Color(hex: 0xEBEBF5).opacity(0.32)
        static let label4 = Color(hex: 0xEBEBF5).opacity(0.18)

        static let accent = Color(hex: 0xFB7299)
        static let accentSoft = Color(hex: 0x3B2329)

        /// 玻璃底色：黑 40%（深色下要更透，不然发灰）。
        static let glass = Color.black.opacity(0.40)
        static let glassBlur: CGFloat = 18
        /// 选中项高亮块：白 12%。
        static let selectionFill = Color.white.opacity(0.12)
    }

    // MARK: - 圆角 §3

    enum Radius {
        /// Hero / 瀑布卡。
        static let card: CGFloat = 12
        /// 卡内缩略图。
        static let thumb: CGFloat = 8
        /// 分享磁贴。
        static let tile: CGFloat = 12
        /// 设置组卡。
        static let group: CGFloat = 10
        /// 搜索条。
        static let searchBar: CGFloat = 10
        /// 悬浮玻璃 Tab 条（胶囊，高/2）。
        static let capsule: CGFloat = 28
        /// 选中项高亮块。
        static let selection: CGFloat = 10
    }

    // MARK: - 阴影 §3（只用一层）

    enum Shadow {
        /// 卡片阴影：黑 6% / y=2 / 半径 8。
        static let card = (color: Color.black.opacity(0.06), radius: CGFloat(8), y: CGFloat(2))
        /// Hero 卡：黑 8% / y=4 / 半径 14。
        static let hero = (color: Color.black.opacity(0.08), radius: CGFloat(14), y: CGFloat(4))
        /// 悬浮玻璃 Tab 条：黑 10% / y=2 / 半径 12。
        static let glass = (color: Color.black.opacity(0.10), radius: CGFloat(12), y: CGFloat(2))
    }

    // MARK: - 字阶 §2

    /// 一个字阶条目：字号、字重、动态类型基准、行高。
    struct TypeSpec {
        let size: CGFloat
        let weight: UIFont.Weight
        let textStyle: UIFont.TextStyle
        let lineHeight: CGFloat
    }

    enum Typeface {
        /// Hero 卡底部大标题。
        static let heroTitle = TypeSpec(size: 24, weight: .bold, textStyle: .largeTitle, lineHeight: 30)
        /// 分区标题。
        static let sectionTitle = TypeSpec(size: 20, weight: .bold, textStyle: .title2, lineHeight: 25)
        /// 卡片标题（两行截断）、列表行标题、动态昵称。
        static let cardTitle = TypeSpec(size: 17, weight: .medium, textStyle: .body, lineHeight: 22)
        /// 正文、简介、评论正文、按钮文字。
        static let body = TypeSpec(size: 15, weight: .regular, textStyle: .body, lineHeight: 20)
        /// 副行（UP 名 · 播放量）、评论元信息。
        static let caption = TypeSpec(size: 13, weight: .regular, textStyle: .footnote, lineHeight: 18)
        /// 时间、评论数、徽章数字、时长角标。
        static let meta = TypeSpec(size: 12, weight: .regular, textStyle: .caption1, lineHeight: 16)
        /// 底栏标签。
        static let tabLabel = TypeSpec(size: 11, weight: .medium, textStyle: .caption2, lineHeight: 13)

        /// 全部七级（自检用：不允许出现第八级）。
        static let all: [TypeSpec] = [
            heroTitle, sectionTitle, cardTitle, body, caption, meta, tabLabel,
        ]
    }

    /// 不随动态类型缩放的静态字阶（基准字号）。
    enum Font {
        static let heroTitle = SwiftUI.Font.app(Typeface.heroTitle)
        static let sectionTitle = SwiftUI.Font.app(Typeface.sectionTitle)
        static let cardTitle = SwiftUI.Font.app(Typeface.cardTitle)
        static let body = SwiftUI.Font.app(Typeface.body)
        static let caption = SwiftUI.Font.app(Typeface.caption)
        static let meta = SwiftUI.Font.app(Typeface.meta)
        static let tabLabel = SwiftUI.Font.app(Typeface.tabLabel)
    }

    // MARK: - 间距与网格 §4、§8

    enum Metric {
        /// 页面左右边距（全 App 一致）。
        static let pageMargin: CGFloat = 20
        /// 卡片内文字区左右内缩。
        static let cardPadH: CGFloat = 16
        /// 卡片内文字区上内缩。
        static let cardPadTop: CGFloat = 8
        /// 卡片内文字区下内缩。
        static let cardPadBottom: CGFloat = 12
        /// 同屏纵向间距只允许这几档。
        enum Grid {
            /// 4：元素内部微间距（图标与文字、标签与数字）。
            static let xs: CGFloat = 4
            /// 8：元素内部的行间距。
            static let sm: CGFloat = 8
            /// 12：卡片纵向间距。
            static let md: CGFloat = 12
            /// 20：分区标题行 → 第一张卡。
            static let lg: CGFloat = 20
            /// 28：分区间距。
            static let xl: CGFloat = 28
            /// 全部档位（自检用）。
            static let all: [CGFloat] = [xs, sm, md, lg, xl]
        }
        /// 可点控件的最小命中区。
        static let hitArea: CGFloat = 44
        /// 卡片纵向间距（列表内）。
        static let cardSpacing: CGFloat = 12
        /// 分隔线与卡片左右边距一致（同为 20）。
        static let separatorInset: CGFloat = 20
        /// Hero 卡宽（393 − 40）。
        static let heroWidth: CGFloat = 353
        static let heroTextPadH: CGFloat = 16
        static let heroTextPadV: CGFloat = 12
        /// 分区标题行 → 第一张卡。
        static let sectionGap: CGFloat = 20
        static let sectionTitleH: CGFloat = 44
        /// 横滑卡宽 / 间距（批 B：14.5 → 12）。
        static let railCardW: CGFloat = 215
        static let railGap: CGFloat = 12
        /// 区块之间。
        static let blockGap: CGFloat = 28

        /// 悬浮胶囊本体高。
        static let tabBarH: CGFloat = 56
        /// 胶囊左右各留 20。
        static let tabBarSide: CGFloat = 20
        /// 胶囊底边距屏底 14（安全区自动垫在下面）。
        static let tabBarBottom: CGFloat = 14
        /// 滚动内容底部内边距：胶囊高 + 底距 12 + 安全区。
        static let contentBottomInset: CGFloat = 56 + 12 + 34
        /// 选中项高亮块。
        static let selectionW: CGFloat = 58
        static let selectionH: CGFloat = 34
        /// 底栏图标。
        static let tabIcon: CGFloat = 25
    }
}

// MARK: - 深浅色取色

extension Apple {
    static func bg(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.bg : Light.bg }
    static func bgGrouped(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.bgGrouped : Light.bgGrouped }
    static func card(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.card : Light.card }
    static func cardInset(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.cardInset : Light.cardInset }
    static func sep(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.sep : Light.sep }
    static func label(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.label : Light.label }
    static func label2(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.label2 : Light.label2 }
    static func label3(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.label3 : Light.label3 }
    static func label4(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.label4 : Light.label4 }
    static func accent(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.accent : Light.accent }
    static func accentSoft(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.accentSoft : Light.accentSoft }
    static func systemBlue(_ scheme: ColorScheme) -> Color { Light.systemBlue }
    /// 玻璃覆色：浅色白 55%、深色黑 40%。
    static func glass(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.glass : Light.glass }
    /// 选中项高亮块：浅色淡粉底（粉 8%）、深色白 12%。
    static func selectionFill(_ scheme: ColorScheme) -> Color { scheme == .dark ? Dark.selectionFill : Light.selectionFill }
}

// MARK: - 字体

extension SwiftUI.Font {
    /// 苹果字阶的静态基准字体（不随动态类型缩放；需要缩放用 `.appleFont(_:)`）。
    static func app(_ spec: Apple.TypeSpec) -> SwiftUI.Font {
        SwiftUI.Font.system(size: spec.size, weight: spec.fontWeight)
    }
}

extension Apple.TypeSpec {
    /// `UIFont.Weight` → `SwiftUI.Font.Weight`。
    var fontWeight: SwiftUI.Font.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }
}

/// 动态类型缩放，字号封顶 `.xxLarge`（同现有 `biliFont` 的约定）。
struct AppleFontModifier: ViewModifier {
    let spec: Apple.TypeSpec
    @Environment(\.sizeCategory) private var sizeCategory

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: SwiftUI.Font {
        let base = UIFont.systemFont(ofSize: spec.size, weight: spec.weight)
        let metrics = UIFontMetrics(forTextStyle: spec.textStyle)
        let scaled = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: sizeCategory.appleContentSizeCategory)
        )
        let cap = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraExtraLarge)
        )
        return SwiftUI.Font(scaled.pointSize > cap.pointSize ? cap : scaled)
    }
}

extension ContentSizeCategory {
    var appleContentSizeCategory: UIContentSizeCategory {
        switch self {
        case .extraSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .extraLarge: return .extraLarge
        case .extraExtraLarge: return .extraExtraLarge
        case .extraExtraExtraLarge: return .extraExtraExtraLarge
        case .accessibilityMedium: return .accessibilityMedium
        case .accessibilityLarge: return .accessibilityLarge
        case .accessibilityExtraLarge: return .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge: return .accessibilityExtraExtraLarge
        @unknown default: return .large
        }
    }
}

extension View {
    /// 用苹果字阶写字（§2），跟随系统字号，封顶 `.xxLarge`。
    func appleFont(_ spec: Apple.TypeSpec) -> some View {
        modifier(AppleFontModifier(spec: spec))
    }

    /// 用已经建好的字体写字（不缩放）。
    func appleFont(_ font: SwiftUI.Font) -> some View {
        self.font(font)
    }
}
