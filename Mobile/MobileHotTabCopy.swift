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

/// 热门榜的播放量 / 弹幕量格式化。
///
/// 统一走 `MobileFormat.count`（批 B §1.4）：`<1万` 显数字（无千分位）、
/// `万` / `亿` 一位小数，数字与单位之间不加空格。
enum MobileHotTabCount {
    static func text(_ count: Int) -> String {
        MobileFormat.count(count)
    }
}
