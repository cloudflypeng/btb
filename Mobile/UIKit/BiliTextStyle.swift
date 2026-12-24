import UIKit
import Foundation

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
