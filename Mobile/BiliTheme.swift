import SwiftUI
import UIKit

/// B 站 iOS 现版还原用的设计 token（规格 §1）。
///
/// 只给手机端用；Mac 端继续用 `AppTheme`，不受影响。
enum Bili {
    // MARK: 颜色 §1.1 / §1.2

    static let pink = Color(hex: 0xFB7299)
    static let overlayText = Color.white
    /// 封面底部蒙层：黑 55% → 0（§1.1）。
    static let scrim = Color.black.opacity(0.55)
    /// 时长角标底色（黑 55%）。
    static let badgeFill = Color.black.opacity(0.55)
    /// 纯黑占位（视频区永远是黑）。
    static let videoBlack = Color.black
    /// 封面上的次要图标（弹幕关闭时的斜线图标）：深色下也用浅色值。
    static let ink3Light = Color(hex: 0x9499A0)

    static func pinkSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x3B2329) : Color(hex: 0xFFECF1)
    }

    static func blue(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x33B5E8) : Color(hex: 0x00AEEC)
    }

    static func blueSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x10303C) : Color(hex: 0xE6F7FD)
    }

    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xE7E9EB) : Color(hex: 0x18191C)
    }

    static func ink2(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xA4A9B0) : Color(hex: 0x61666D)
    }

    static func ink3(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x7C828A) : Color(hex: 0x9499A0)
    }

    static func line(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2A2C30) : Color(hex: 0xE3E5E7)
    }

    static func fieldBorder(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x34373C) : Color(hex: 0xC9CCD2)
    }

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x17181A) : Color(hex: 0xFFFFFF)
    }

    static func canvasAlt(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x101113) : Color(hex: 0xF4F5F6)
    }

    /// 07 三格图标底、头图占位（§1.1）：浅 `#F7F8F9` / 深 `#232528`。
    static func entryFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x232528) : Color(hex: 0xF7F8F9)
    }

    /// 加载骨架条（§9）：浅 `#F1F2F3` / 深 `#232528`。
    static func skeletonFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x232528) : Color(hex: 0xF1F2F3)
    }

    /// 时长角标底：黑 65%（§3.2）。
    static let durationFill = Color.black.opacity(0.65)

    /// 封面底部 30–34pt 的渐变：上透明、下黑 55%。`height` 由调用方给。
    static var coverScrim: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0), location: 0),
                .init(color: .black.opacity(0.55), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// 字阶 §1.3。所有字号都走 `UIFontMetrics` 缩放，封顶 `.xxLarge`。
enum BiliTextStyle {
    case pageTitle
    case titleBar
    case videoTitle
    case section
    case tab(Bool)
    case body
    case bodyMedium
    case gridTitle
    case sub
    case sub12
    case caption
    case meta
    case badge
    case tabLabel(Bool)
    case pill
    case cardTitle
    case postBody
    case rowName(Bool)
    case segTab(Bool)
    case frequentTitle
    case cardName
    case videoCardTitle
    case tag12
    case statsNum
    case actionNum
    case summary13
    case tag13
    case coverMeta
    case durationBadge

    var spec: (size: CGFloat, weight: UIFont.Weight, textStyle: UIFont.TextStyle) {
        switch self {
        case .pageTitle: (18, .semibold, .headline)
        case .titleBar: (16, .semibold, .headline)
        case .videoTitle: (17, .semibold, .headline)
        case .section: (16, .semibold, .headline)
        case .tab(let selected): (16, selected ? .semibold : .medium, .body)
        case .body: (15, .regular, .body)
        case .bodyMedium: (15, .medium, .body)
        case .gridTitle: (14, .medium, .subheadline)
        case .sub: (15, .regular, .subheadline)
        case .sub12: (12, .regular, .caption1)
        case .caption: (13, .regular, .footnote)
        case .meta: (12, .regular, .caption1)
        case .badge: (11, .semibold, .caption2)
        case .tabLabel(let selected): (10, selected ? .semibold : .medium, .caption2)
        case .pill: (13, .semibold, .footnote)
        case .cardTitle: (16, .semibold, .body)
        case .postBody: (16, .regular, .body)
        case .rowName(let unread): (15, unread ? .semibold : .regular, .body)
        case .segTab(let selected): (selected ? 17 : 15, selected ? .semibold : .medium, .body)
        case .frequentTitle: (14, .semibold, .subheadline)
        case .cardName: (15, .semibold, .body)
        case .videoCardTitle: (17, .semibold, .body)
        case .tag12: (12, .medium, .caption1)
        case .statsNum: (15, .medium, .body)
        case .actionNum: (12, .medium, .caption1)
        case .summary13: (13, .regular, .footnote)
        case .tag13: (13, .medium, .footnote)
        case .coverMeta: (12, .semibold, .caption1)
        case .durationBadge: (10, .semibold, .caption2)
        }
    }
}

extension BiliTextStyle {
    /// 和 `biliFont` 同一套缩放的 `UIFont`，给需要自己算行距的地方用。
    func uiFont(for category: ContentSizeCategory) -> UIFont {
        let spec = self.spec
        let base = UIFont.systemFont(ofSize: spec.size, weight: spec.weight)
        let metrics = UIFontMetrics(forTextStyle: spec.textStyle)
        let scaled = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: category.biliUIContentSizeCategory)
        )
        let cap = metrics.scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraExtraLarge)
        )
        return scaled.pointSize > cap.pointSize ? cap : scaled
    }
}

/// 把字阶落到 SwiftUI：跟随系统字号，封顶 `.xxLarge`（超出按 xxLarge 渲染）。
struct BiliFontModifier: ViewModifier {
    let style: BiliTextStyle
    var numeric = false
    @Environment(\.sizeCategory) private var sizeCategory

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: Font {
        let result = Font(style.uiFont(for: sizeCategory))
        return numeric ? result.monospacedDigit() : result
    }
}

extension ContentSizeCategory {
    fileprivate var biliUIContentSizeCategory: UIContentSizeCategory {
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
        case .accessibilityExtraExtraExtraLarge: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }
}

extension View {
    /// 用 B 站字阶写字（规格 §1.3）；数字用 `numeric: true` 走等宽数字。
    func biliFont(_ style: BiliTextStyle, numeric: Bool = false) -> some View {
        modifier(BiliFontModifier(style: style, numeric: numeric))
    }
}
