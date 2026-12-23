import Foundation

/// 二级页 / 弹层的路由参数（非 UI 类型，UIKit 与旧 SwiftUI 页共用）。

struct MobileUPRoute: Hashable {
    let mid: Int64
    let name: String
    let avatarURL: URL?
}

enum MobileDiscoverRoute: String, Identifiable, Hashable {
    case ranking
    case weekly
    case partitions
    case articles
    case topics

    var id: String { rawValue }
}

struct MobileAnimeRoute: Hashable, Identifiable {
    let seasonID: Int64

    var id: Int64 { seasonID }
}

struct MobileArticleRoute: Hashable, Identifiable {
    let articleID: Int64

    var id: Int64 { articleID }
}
