import Foundation
import UIKit

/// 批次三的占位数据集中放在这里（规格 §0）：以后接真接口只换这一处，
/// 界面上不出现「示例」「测试」字样，文案按真实语气写。
enum PlaceholderData {

    // MARK: 每周必看

    struct WeeklyEntry: Identifiable, Hashable {
        let id: Int
        let title: String
        let intro: String
        let coverURL: URL?
    }

    static let weeklyEntries: [WeeklyEntry] = [
        WeeklyEntry(
            id: 1,
            title: "一周热榜里被反复安利的十部神作",
            intro: "12:36 · 播放 316.4万",
            coverURL: nil
        ),
        WeeklyEntry(
            id: 2,
            title: "野外生存挑战：只在背包里带上三样东西",
            intro: "08:52 · 播放 199.7万",
            coverURL: nil
        ),
        WeeklyEntry(
            id: 3,
            title: "把老电影重新配乐，结果意外地好听",
            intro: "21:08 · 播放 189.9万",
            coverURL: nil
        ),
        WeeklyEntry(
            id: 4,
            title: "手把手教你做一道十分钟搞定的家常菜",
            intro: "09:41 · 播放 132.6万",
            coverURL: nil
        ),
        WeeklyEntry(
            id: 5,
            title: "城市里最安静的角落，凌晨四点的街道",
            intro: "15:27 · 播放 88.2万",
            coverURL: nil
        ),
    ]

    /// 本期已看完的数量（进度条文案「本期已看完 2/5」）。
    static let weeklyWatchedCount = 2

    // MARK: 推送

    struct PushEntry: Identifiable, Hashable {
        let id: Int
        let title: String
        let time: String
        let symbol: String
    }

    static let pushEntries: [PushEntry] = [
        PushEntry(id: 1, title: "你关注的 UP 主更新了新的视频", time: "10 分钟前", symbol: "play.rectangle"),
        PushEntry(id: 2, title: "你收藏的合集有新的一期", time: "2 小时前", symbol: "rectangle.stack"),
        PushEntry(id: 3, title: "你关注的分区有新内容", time: "昨天", symbol: "square.grid.2x2"),
    ]

    // MARK: 搜索发现

    struct SearchDiscoverItem: Identifiable, Hashable {
        let id: Int
        let title: String
        let subtitle: String
    }

    static let searchDiscoverItems: [SearchDiscoverItem] = [
        SearchDiscoverItem(id: 1, title: "每周必看", subtitle: "每周五更新的精选合集"),
        SearchDiscoverItem(id: 2, title: "入站必刷", subtitle: "根据你的口味推荐"),
        SearchDiscoverItem(id: 3, title: "排行榜", subtitle: "全站热门视频"),
    ]

    // MARK: 热搜

    enum HotBadge {
        case hot
        case new
        case rising

        var symbol: String {
            switch self {
            case .hot: return "flame.fill"
            case .new: return "sparkles"
            case .rising: return "arrow.up"
            }
        }

        var color: UIColor {
            switch self {
            case .hot: return UIColor(hex: 0xFF5C5C)
            case .new: return UIColor(hex: 0x3EA6FF)
            case .rising: return UIColor(hex: 0x9499A0)
            }
        }
    }

    struct HotKeyword: Identifiable, Hashable {
        let id: Int
        let title: String
        let badge: HotBadge?
    }

    static let hotKeywords: [HotKeyword] = [
        HotKeyword(id: 1, title: "国创动画新番", badge: .hot),
        HotKeyword(id: 2, title: "夏日番剧推荐", badge: .new),
        HotKeyword(id: 3, title: "纪录片榜单", badge: .rising),
        HotKeyword(id: 4, title: "城市漫游", badge: nil),
        HotKeyword(id: 5, title: "家常菜教程", badge: nil),
        HotKeyword(id: 6, title: "独立游戏推荐", badge: nil),
        HotKeyword(id: 7, title: "露营装备清单", badge: nil),
        HotKeyword(id: 8, title: "考研经验分享", badge: nil),
        HotKeyword(id: 9, title: "摄影技巧", badge: nil),
        HotKeyword(id: 10, title: "钢琴入门", badge: nil),
    ]

    // MARK: 分区

    struct PartitionSubItem: Identifiable, Hashable {
        let id: Int
        let name: String
        let symbol: String
    }

    static let partitionSubItems: [PartitionSubItem] = [
        PartitionSubItem(id: 1, name: "MAD·AMV", symbol: "music.note"),
        PartitionSubItem(id: 2, name: "手书·鬼畜", symbol: "wand.and.stars"),
        PartitionSubItem(id: 3, name: "音MAD", symbol: "waveform"),
        PartitionSubItem(id: 4, name: "教程演示", symbol: "graduationcap"),
    ]
}
