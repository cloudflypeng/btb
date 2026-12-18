import SwiftUI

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

/// 通用空态 / 错误态组件（规格 §6）：图标 32 `ink3` + 主文案 15 `ink2` + 动作 13 `pink`。
/// 所有页面的空 / 错文案都走 `LandingCopy`，改文案只改一处。
struct MobileLandingStateView: View {
    let icon: String
    let title: String
    /// 副文案（一句可执行的下一步）：13 `ink3`。
    var subtitle: String?
    /// 可点的动作（点回首页等）：13 `pink`。
    var actionTitle: String?
    var action: (() -> Void)?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
            Text(title)
                .biliFont(.body)
                .foregroundStyle(Bili.ink2(scheme))
                .multilineTextAlignment(.center)
            if let subtitle {
                Text(subtitle)
                    .biliFont(.caption)
                    .foregroundStyle(Bili.ink3(scheme))
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .biliFont(.caption)
                        .foregroundStyle(Bili.pink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(actionTitle)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
        .multilineTextAlignment(.center)
    }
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

/// 通用错误态：加载失败，请重试 + 重试。
struct MobileLandingErrorView: View {
    var message: String = LandingCopy.errorTitle
    let retry: () -> Void

    var body: some View {
        MobileLandingStateView(
            icon: "exclamationmark.triangle",
            title: message,
            actionTitle: LandingCopy.errorAction,
            action: retry
        )
    }
}

/// 调试开关：模拟器上用环境变量 BTB_DEBUG_STATE=empty / error 强制空态或错误态，方便验收截图。
enum LandingDebug {
    static var state: String? {
        ProcessInfo.processInfo.environment["BTB_DEBUG_STATE"]
    }

    static var forceEmpty: Bool { state == "empty" }
    static var forceError: Bool { state == "error" }
}
