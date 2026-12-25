import Foundation

// 批次三的全局文案收口（空态 / 错误态 / 播放页 / 登录 / 调试开关）。

/// 批次三的全局文案收口：所有空态 / 错误态的可见文字都放在这里（规格 §6 + 文案定稿 §1）。
enum LandingCopy {
    // MARK: 分区落地页
    static let partitionEmptyTitle = "这个分区还没有内容"
    static let partitionEmptyAction = "去首页看看"

    // MARK: 排行榜页
    static let rankingEmptyTitle = "这个榜单还没有内容"
    static let rankingEmptyAction = "明天再来看看"

    // MARK: 每周必看页
    static let weeklyEmptyTitle = "本期精选还没准备好"
    static let weeklyEmptyAction = "下期周五见"
    static let weeklySubtitle = "本期精选 · 每期周五更新"

    // MARK: 搜索页
    static func searchEmptyTitle(keyword: String) -> String {
        "没有搜到「\(keyword)」"
    }
    static let searchEmptyAction = "换个词试试"

    // MARK: 推送页
    static let pushEmptyTitle = "还没有推送"
    static let pushEmptyAction = "有新内容时我们会告诉你"

    // MARK: 通用错误
    static let errorTitle = "加载失败，请重试"
    static let errorAction = "重试"

    // MARK: 其它
    static let aboutPartitionTitle = "关于该分区"
    static let rankingMoreTitle = "全部上榜视频"
    static let hotSearchGroupTitle = "热搜榜"
    static let hotSearchFullTitle = "完整榜单"
    static let searchHistoryGroupTitle = "搜索历史"
    static let searchDiscoverGroupTitle = "搜索发现"
    static let clearHistoryConfirm = "清空搜索历史？"
    static let clearHistoryCancel = "取消"
    static let clearHistoryConfirmAction = "清空"
}

/// 播放页（简介 / 评论 tab、分享·更多弹层）的文案收口（规格 §1 / §3）。
enum PlayerCopy {
    // MARK: 评论区
    static let commentsEmptyTitle = "评论还没有内容"
    static let commentsEmptyAction = "来发第一条评论"
    static let commentInputPlaceholder = "说点什么…"
    static let commentInputLabel = "发一条友善的评论"
    static let commentSend = "发送"
    static let commentSendFailed = "发送失败，请重试"
    static let commentReply = "回复"
    static let commentExpand = "展开全文"
    static let commentCollapse = "收起全文"
    static let commentMore = "更多"
    static let commentSortHot = "最热"
    static let commentSortLatest = "最新"
    static let commentSortTitle = "最热 · 最新"
    static let commentSortLabel = "评论排序"
    static let commentNoMore = "没有更多评论了"
    static func commentRepliesAll(_ count: Int) -> String {
        "查看全部 \(count) 条回复 ›"
    }

    // MARK: 分享 / 更多弹层
    static let shareSystem = "系统分享"
    static let shareCopyLink = "复制链接"
    static let shareCopied = "链接已复制"
    static let tileDownload = "缓存到本地"
    static let tileWatchLater = "稍后再看"
    static let tileCast = "投屏"
    static let tileCached = "已缓存"
    static let settingRate = "倍速"
    static let settingAutoPlay = "自动连播"
    static let settingSubtitle = "字幕"
    static let settingQuality = "清晰度"
    static let settingDanmaku = "弹幕设置"
}

/// 未登录拦截的三句固定文案（赵奇定稿 §6）。
enum LoginCopy {
    /// 需要登录才能看的内容（收藏 / 观看记录）
    static let syncFavoritesAndHistory = "登录后同步收藏和观看记录"
    /// 点关注
    static let followUP = "登录后关注 UP 主"
    /// 点发布
    static let publish = "登录后发布内容"
}


/// 调试开关：模拟器上用环境变量 BTB_DEBUG_STATE=empty / error 强制空态或错误态，方便验收截图。
/// Release 构建里完全失效（不读环境变量），线上无法触发任何调试态。
enum LandingDebug {
    static var state: String? {
        #if DEBUG
        return ProcessInfo.processInfo.environment["BTB_DEBUG_STATE"]
        #else
        return nil
        #endif
    }

    static var forceEmpty: Bool { state == "empty" }
    static var forceError: Bool { state == "error" }

    /// 收藏夹网格页的验收态：
    /// - `preview`：用本地假数据渲染网格（没有账号时核对卡片版式）；
    /// - `loading`：强制骨架态；
    /// - `login`：强制登录门槛页。
    static var forceFavoritePreview: Bool { state == "preview" }
    static var forceFavoriteSkeleton: Bool { state == "loading" }
    static var forceFavoriteLogin: Bool { state == "login" }
    /// 收藏夹页是否处在调试验收态（此时允许在没有账号时进入收藏夹页）。
    static var isFavoriteDebugState: Bool {
        ["preview", "loading", "login", "empty", "error"].contains(state ?? "")
    }
}
