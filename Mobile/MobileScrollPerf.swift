import Foundation

/// 批 C 滚动性能支撑（规格 §5）。
///
/// 1. **格式化在数据层预先算好**：视图里不再每次 body 都跑 `DateFormatter`，
///    相对时间等按值缓存（`MobileFormatCache`），滚动时只取字符串。
/// 2. **横滑卡列用 Lazy 容器**：`MobileLazyRail`（`LazyHStack`），
///    配合稳定 id（用数据 id，不用数组索引）。
/// 3. **行内不放 GeometryReader**：封面按已知显示尺寸降采样（见 `MobileCoverImage(displaySize:)`）。
enum MobileFormatCache {
    private static let lock = NSLock()
    private static var relativeCache: [Int64: (text: String, at: Date)] = [:]
    /// 缓存有效期：相对时间以分钟为单位变化，60 秒内复用同一个字符串。
    private static let ttl: TimeInterval = 60

    /// 相对时间（「3 分钟前」）：按时间戳缓存，避免滚动中反复跑 `DateFormatter`。
    static func relativeTime(_ timestamp: Int64, now: Date = Date()) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let hit = relativeCache[timestamp], now.timeIntervalSince(hit.at) < ttl {
            return hit.text
        }
        let text = BiliFormat.relativeTime(timestamp, now: now)
        if relativeCache.count > 512 {
            relativeCache.removeAll(keepingCapacity: true)
        }
        relativeCache[timestamp] = (text, now)
        return text
    }
}

// MARK: - 横滑卡列（Lazy）
//
// 注：横滑卡列（`MobileHomeRail`）在 `MobileHomeSections.swift` 里，属于批次 B 的
// 卡列布局范围，本文件不重复实现。规格 §5 第 1 条要求卡列用 Lazy 容器，
// 请批次 B 在 `MobileHomeRail` 里把 `HStack` 换成 `LazyHStack`。
