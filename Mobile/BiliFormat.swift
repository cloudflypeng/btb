import Foundation

/// 时间与数字格式（批 B §1.4）。
///
/// **唯一实现已经挪到 `MobileFormat`**（`Mobile/MobileFormat.swift`），
/// 这个壳保留只是为了旧调用点不用一次改完；新代码一律用 `MobileFormat`。
enum BiliFormat {
    /// ≥1 亿「X.X亿」、≥1 万「X.X万」，否则原数。
    static func count(_ value: Int) -> String {
        MobileFormat.count(value)
    }

    /// 接口已给出「5.4万」这类文案时直接用；纯数字按统一规则格式化。
    static func compactNumeric(_ text: String) -> String {
        MobileFormat.compactNumeric(text)
    }

    /// <1 分钟「刚刚」；<60 分钟「N 分钟前」；<24 小时「N 小时前」；
    /// 昨天「昨天」；今年「M月D日」；跨年「YYYY年M月D日」。
    static func relativeTime(_ timestamp: Int64, now: Date = Date()) -> String {
        MobileFormat.relativeTime(timestamp, now: now)
    }

    /// 接口字符串时间：unix 秒、`yyyy-MM-dd HH:mm:ss` 或原样截断。
    static func relativeTime(string text: String?, now: Date = Date()) -> String {
        MobileFormat.relativeTime(string: text, now: now)
    }
}
