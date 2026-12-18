import Foundation

/// 第二批规格 §1.4：时间与数字格式。
enum BiliFormat {
    /// ≥1 亿「X.X亿」、≥1 万「X.X万」（去尾 0：1.0万 → 1万），否则原数。
    static func count(_ value: Int) -> String {
        if value >= 100_000_000 {
            return trimZero(Double(value) / 100_000_000) + "亿"
        }
        if value >= 10_000 {
            return trimZero(Double(value) / 10_000) + "万"
        }
        return "\(value)"
    }

    /// 接口已给出「5.4万」这类文案时直接用；纯数字按 §1.4 格式化。
    static func compactNumeric(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        if let n = Int(trimmed) { return count(n) }
        return trimmed
    }

    private static func trimZero(_ value: Double) -> String {
        var text = String(format: "%.1f", value)
        if text.hasSuffix(".0") { text.removeLast(2) }
        return text
    }

    /// <1 分钟「刚刚」；<60 分钟「N分钟前」；<24 小时「N小时前」；
    /// 昨天「昨天 HH:mm」；今年「M月D日」；跨年「YYYY年M月D日」。
    static func relativeTime(_ timestamp: Int64, now: Date = Date()) -> String {
        guard timestamp > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let seconds = now.timeIntervalSince(date)
        if seconds < 0 { return "刚刚" }
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60))分钟前" }
        if seconds < 86400 { return "\(Int(seconds / 3600))小时前" }
        let calendar = Calendar(identifier: .gregorian)
        if calendar.isDate(date, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: now) ?? now) {
            return "昨天 " + timeFormatter.string(from: date)
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return monthDayFormatter.string(from: date)
        }
        return fullFormatter.string(from: date)
    }

    /// 接口字符串时间：unix 秒、`yyyy-MM-dd HH:mm:ss` 或原样截断。
    static func relativeTime(string text: String?, now: Date = Date()) -> String {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return "" }
        if let ts = Int64(raw) { return relativeTime(ts, now: now) }
        if let date = serverFormatter.date(from: raw) {
            return relativeTime(Int64(date.timeIntervalSince1970), now: now)
        }
        return String(raw.prefix(16))
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f
    }()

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
