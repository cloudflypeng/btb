import Foundation

/// 首页「热门」tab 的文案（批次四规格 §2.4）。
///
/// 单独放在本文件里，避免和播放页那一批共用的 `LandingCopy` 冲突。
enum MobileHotTabCopy {
    /// 空态标题。
    static let emptyTitle = "热门还没有内容"
    /// 空态下一步。
    static let emptyAction = "下拉刷新试试"
    /// 错误态标题。
    static let errorTitle = "加载失败，请重试"
    /// 错误态按钮。
    static let errorAction = "重试"
}

/// 热门榜的播放量 / 弹幕量格式化（规格 §2.2）：
/// ≥1 万显示「316.4万」，<1 万显示整数千分位（如「8,314」）。
enum MobileHotTabCount {
    static func text(_ count: Int) -> String {
        let value = Double(count)
        if value >= 100_000_000 {
            return String(format: "%.1f亿", value / 100_000_000)
        }
        if value >= 10_000 {
            return String(format: "%.1f万", value / 10_000)
        }
        return grouped(count)
    }

    private static func grouped(_ count: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: NSNumber(value: count)) ?? "\(count)"
    }
}
