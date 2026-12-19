import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 批 C 触感映射（规格 §3）。
///
/// | 事件 | 档位 |
/// |---|---|
/// | Tab 切换 / 倍速 / 清晰度 / 选中 | selection |
/// | 列表项选中 / 分区标题点击 / 折叠展开 / 卡片按下 | light |
/// | 点赞 / 投币 / 收藏成功 / 长按触发 / 刷新完成 | medium |
/// | 提交 / 发送成功 | heavy |
/// | 操作失败（加载失败、发送失败） | notification(.error) |
/// | 操作成功（刷新完成等） | notification(.success) |
///
/// 规则：
/// - **一次操作只发一次**，不叠加（`refreshComplete` 只发一次 success，不 medium + success 连发）。
/// - 触感不单独承担信息：每个有触感的操作屏幕上都有对应的视觉变化。
/// - 系统「减弱动态效果」开启时触感**保留**。
enum MobileHaptics {
    #if canImport(UIKit)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    /// 选择类：Tab 切换、倍速 / 清晰度切换、勾选。
    static func selection() {
        selectionGenerator.prepare()
        selectionGenerator.selectionChanged()
    }

    /// 轻：列表项选中、分区标题点击、折叠 / 展开、卡片按下。
    static func light() {
        lightGenerator.prepare()
        lightGenerator.impactOccurred()
    }

    /// 中：点赞 / 投币 / 收藏成功、长按触发、刷新完成。
    static func medium() {
        mediumGenerator.prepare()
        mediumGenerator.impactOccurred()
    }

    /// 重：提交 / 发送成功。
    static func heavy() {
        heavyGenerator.prepare()
        heavyGenerator.impactOccurred()
    }

    /// 成功（notification）。
    static func success() {
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.success)
    }

    /// 失败（notification）。
    static func error() {
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.error)
    }

    /// 刷新完成：**只发一次** success（规格表里写的是 medium + success，但「不叠加」规则优先）。
    static func refreshComplete() {
        success()
    }

    /// 发送 / 提交成功：heavy。
    static func sendSucceeded() {
        heavyGenerator.prepare()
        heavyGenerator.impactOccurred()
    }

    /// 发送 / 提交失败：error。
    static func sendFailed() {
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.error)
    }
    #else
    static func selection() {}
    static func light() {}
    static func medium() {}
    static func heavy() {}
    static func success() {}
    static func error() {}
    static func refreshComplete() {}
    static func sendSucceeded() {}
    static func sendFailed() {}
    #endif
}
