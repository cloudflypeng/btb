import Foundation

/// 批次三的落地页数据接口：直接走 `AppModel` 的 core transport，
/// 不改动共享的 AppModel（`core` 在同一 target 内可见）。
enum LandingAPI {
    /// 分区视频流：按分区 rid 过滤（关键词兜底），`order` 为空是默认排序，"pubdate" 是最新。
    static func partitionVideos(
        core: any CoreTransport,
        partition: LandingPartition,
        order: String?,
        page: Int
    ) async throws -> [VideoItem] {
        var params: [String: JSONValue] = [
            "keyword": .string(partition.name),
            "search_type": .string("video"),
            "page": .number(Double(page)),
            "page_size": .number(30),
            "tids": .string(String(partition.rid)),
        ]
        if let order, !order.isEmpty {
            params["order"] = .string(order)
        }
        let value = try await core.call("search.type", params: params)
        let response = try CoreCoding.decode(UpstreamResponse<SearchPageData<SearchVideo>>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        return (response.data?.result ?? []).compactMap(VideoItem.init(search:))
    }

    /// 榜单：综合热门用 rid 0，分区榜用分区 rid。
    static func rankingVideos(
        core: any CoreTransport,
        rid: Int
    ) async throws -> [VideoItem] {
        let value = try await core.call("video.rank", params: [
            "rid": .number(Double(rid)),
            "type": .string("all"),
        ])
        let response = try CoreCoding.decode(UpstreamResponse<HotData>.self, from: value)
        guard response.code == 0 else {
            throw BBCoreError.upstream(code: response.code, message: response.message ?? "未知错误")
        }
        return (response.data?.list ?? []).compactMap(VideoItem.init(hot:))
    }
}

/// 分区目录：名字 + rid（rid 走搜索接口的 tids 过滤）。
struct LandingPartition: Identifiable, Hashable {
    let rid: Int
    let name: String
    let icon: String

    var id: Int { rid }

    static let all: [LandingPartition] = [
        LandingPartition(rid: 1, name: "动画", icon: "paintbrush.pointed"),
        LandingPartition(rid: 4, name: "游戏", icon: "gamecontroller"),
        LandingPartition(rid: 36, name: "知识", icon: "lightbulb"),
        LandingPartition(rid: 188, name: "科技", icon: "cpu"),
        LandingPartition(rid: 160, name: "生活", icon: "leaf"),
        LandingPartition(rid: 181, name: "影视", icon: "film"),
        LandingPartition(rid: 5, name: "娱乐", icon: "star"),
        LandingPartition(rid: 3, name: "音乐", icon: "music.note"),
        LandingPartition(rid: 129, name: "舞蹈", icon: "figure.dance"),
        LandingPartition(rid: 119, name: "鬼畜", icon: "wand.and.stars"),
        LandingPartition(rid: 211, name: "美食", icon: "fork.knife"),
    ]
}
