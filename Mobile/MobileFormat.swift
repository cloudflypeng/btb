import Foundation

/// 全 App 统一的数字 / 时间格式（批 B §1.4）。
///
/// 播放量、时长、相对时间**只有这一处**实现，所有屏都从这里取：
/// - 播放量：`<1万` 显数字（无千分位）；`万` / `亿` 一位小数，数字与单位之间**不加空格**。
/// - 时长：`mm:ss`；超过 1 小时 `h:mm:ss`。
/// - 相对时间：`刚刚` / `N 分钟前` / `N 小时前` / `昨天` / `M月D日` / `YYYY年M月D日`。
enum MobileFormat {

    // MARK: - 播放量 / 计数

    /// 播放量、弹幕数、评论数、点赞数共用同一套万 / 亿规则。
    ///
    /// `8342` / `406.1万` / `1.2亿`。
    static func count(_ count: Int) -> String {
        let value = Double(count)
        if value >= 100_000_000 {
            return String(format: "%.1f亿", value / 100_000_000)
        }
        if value >= 10_000 {
            return String(format: "%.1f万", value / 10_000)
        }
        return "\(count)"
    }

    /// 接口已经给了「5.4万」这类文案时直接用；纯数字按统一规则格式化。
    static func compactNumeric(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        if let n = Int(trimmed) { return count(n) }
        return trimmed
    }

    // MARK: - 时长

    /// 时长（封面角标、列表副行）：`mm:ss`，超过 1 小时 `h:mm:ss`。
    ///
    /// 例：`4:55`、`1:02:30`。
    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// 时长（秒 → `mm:ss` / `h:mm:ss`），与 `duration` 同一个实现。
    static func seconds(_ seconds: Double) -> String {
        duration(seconds)
    }

    /// 播放页进度条两侧的时间：等宽两位 `mm:ss`（`01:23`），超过 1 小时 `h:mm:ss`。
    ///
    /// 进度条上显示的是 `01:23 / 04:55`，所以这里补零；封面角标用 `duration`。
    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    /// 把接口给好的时长文案统一一遍：`1:02:30` 保持，`04:55` 保持，
    /// 纯数字（秒）按 `duration` 转成 `m:ss`。
    static func durationText(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        if let seconds = Double(trimmed), seconds > 0 {
            return duration(seconds)
        }
        return trimmed
    }

    // MARK: - 相对时间

    /// 相对时间：`刚刚` / `3 分钟前` / `昨天` / `12月3日` / `2025年12月3日`。
    static func relativeTime(_ timestamp: Int64, now: Date = Date()) -> String {
        guard timestamp > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }
        if seconds < 86400 { return "\(Int(seconds / 3600)) 小时前" }
        let calendar = Calendar(identifier: .gregorian)
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "昨天"
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return monthDayFormatter.string(from: date)
        }
        return fullFormatter.string(from: date)
    }

    /// 接口字符串时间：unix 秒、`yyyy-MM-dd HH:mm:ss` 或原样返回。
    static func relativeTime(string text: String?, now: Date = Date()) -> String {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return "" }
        if let ts = Int64(raw) { return relativeTime(ts, now: now) }
        if let date = serverFormatter.date(from: raw) {
            return relativeTime(Int64(date.timeIntervalSince1970), now: now)
        }
        return raw
    }

    // MARK: - 表单器

    private static let monthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()

    private static let serverFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()
}
