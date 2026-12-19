import SwiftUI
import UIKit

/// 消息页（规格 07）：页头 + 三格入口 + 系统通知与会话行合并流。
struct MobileMessageView: View {
    enum Filter: Hashable {
        case repliesAt
        case likes

        var title: String {
            switch self {
            case .repliesAt: return "回复与@"
            case .likes: return "收到喜欢"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(MobileRouter.self) private var router
    @Environment(\.colorScheme) private var scheme
    @State private var filter: Filter?
    @State private var readIDs = Set<String>()
    /// 左滑删除：本地隐藏（列表数据来自服务端，删除只是不再显示）。
    @State private var deletedIDs = Set<String>()
    @State private var systemDetail: BiliMessageItem?
    @State private var showNewFollowers = false
    @State private var selectedSeason: MobileAnimeRoute?
    @State private var isResolvingVideo = false
    /// 等待状态机：0–400ms 不显示 → 400ms–超时 骨架 → 超时 切失败态（设计规格 §2）。
    @State private var wait = MobileWaitMachine()

    private var state: BiliMessagesState { model.biliMessages }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $systemDetail) { item in
            BiliSystemMessagePage(item: item)
        }
        .navigationDestination(isPresented: $showNewFollowers) {
            BiliNewFollowersPage()
        }
        .navigationDestination(item: $selectedSeason) { route in
            MobileAnimeSeasonView(seasonID: route.seasonID)
        }
        .task(id: model.activeAccount?.mid) {
            if model.hasAccount {
                await model.loadBiliMessages()
            }
        }
        .mobileWait(
            pending: state.isLoading && state.items.isEmpty && state.system == nil,
            failed: state.error != nil,
            machine: wait
        )
        .mobileOfflineBanner()
    }

    // MARK: 页头（高 32，上距 15）

    private var header: some View {
        ZStack {
            Text(filter?.title ?? "消息")
                .appleFont(Apple.Typeface.sectionTitle)
                .foregroundStyle(Apple.label(scheme))
                .accessibilityAddTraits(.isHeader)

            HStack {
                if let filter {
                    Button {
                        self.filter = nil
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Apple.label2(scheme))
                            .frame(width: Apple.Metric.hitArea, height: Apple.Metric.hitArea)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("返回")
                }
                Spacer()
                if model.hasAccount {
                    moreMenu
                }
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 1) // 三点中心距屏右 23（原图 393 下中心 x 370）
        .frame(height: 44)
        .padding(.top, 9)
        .padding(.bottom, 2)
    }

    private var moreMenu: some View {
        Menu {
            Button {
                Task { await model.loadBiliMessages(force: true) }
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            if state.system?.isUnread == true, state.systemCursor > 0 {
                Button {
                    Task {
                        let ok = await model.markBiliSystemRead()
                        model.showToast(ok ? "已全部标为已读" : "操作失败，请重试")
                    }
                } label: {
                    Label("全部标为已读", systemImage: "checkmark.circle")
                }
            }
        } label: {
            BiliVerticalDots()
                .foregroundStyle(Apple.label2(scheme))
                .frame(width: Apple.Metric.hitArea, height: Apple.Metric.hitArea)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("更多操作")
    }

    // MARK: 正文

    @ViewBuilder
    private var content: some View {
        if !model.hasAccount {
            ScrollView {
                BiliMessageStateView(
                    icon: "bubble.left.and.bubble.right",
                    title: "登录后查看消息",
                    message: "登录后可同步回复、点赞和关注",
                    actionTitle: "登录"
                ) {
                    model.presentLogin()
                }
                .frame(maxWidth: .infinity, minHeight: 520)
            }
            .scrollIndicators(.hidden)
        } else {
            switch wait.phase {
            case .failed:
                messageScroll {
                    if state.items.isEmpty && state.system == nil {
                        MobileFailureState { retryMessages() }
                            .padding(.top, 120)
                    } else {
                        // 已经有旧消息：失败只是一条轻提示，不清空列表。
                        VStack(spacing: 0) {
                            MobileFailureBanner { retryMessages() }
                            messageRows
                        }
                    }
                }
            case .skeleton:
                messageScroll {
                    if filter == nil { entriesPlaceholder }
                    BiliMessageSkeleton()
                }
            case .waiting:
                messageScroll {
                    Color.clear.frame(height: 40)
                }
            case .idle:
                let rows = visibleRows
                if rows.isEmpty {
                    messageScroll {
                        if filter == nil { entries }
                        BiliMessageStateView(
                            icon: "bell.slash",
                            title: "还没有新消息",
                            message: "有人回复、@你或点赞时会出现在这里",
                            actionTitle: nil,
                            action: nil
                        )
                        .padding(.top, 90)
                    }
                } else {
                    messageScroll {
                        messageRows
                    }
                }
            }
        }
    }

    /// 会话列表（三格入口 + 系统通知 + 会话行）。
    @ViewBuilder
    private var messageRows: some View {
        let rows = visibleRows
        if filter == nil {
            entries
            systemRow
        }
        LazyVStack(spacing: 0) {
            ForEach(rows) { item in
                // 左滑露出「删除」，右滑无操作（规格 §1.5）。
                MobileSwipeDeleteRow(onDelete: { delete(item) }) {
                    BiliMessageRow(
                        item: item,
                        isUnread: isUnread(item),
                        showsDivider: item.id != rows.last?.id
                    ) {
                        open(item)
                    }
                }
            }
        }
    }

    /// 「重试」：立刻回到骨架态；`loadBiliMessages(force:)` 会用新的请求序号
    /// 覆盖上一次（旧结果回来时会被丢弃，不会叠请求）。
    private func retryMessages() {
        wait.retry()
        Task { await model.loadBiliMessages(force: true) }
    }

    private var visibleRows: [BiliMessageItem] {
        let rows: [BiliMessageItem]
        switch filter {
        case .none:
            rows = state.items
        case .repliesAt:
            rows = state.items.filter { $0.kind == .reply || $0.kind == .at }
        case .likes:
            rows = state.items.filter { $0.kind == .like }
        }
        guard !deletedIDs.isEmpty else { return rows }
        return rows.filter { !deletedIDs.contains($0.id) }
    }

    /// 左滑删除：立即从列表移除 + 文字提示 + light 触感（不靠触感单独传信息）。
    private func delete(_ item: BiliMessageItem) {
        deletedIDs.insert(item.id)
        model.showToast("已删除")
        MobileHaptics.light()
    }

    private func isUnread(_ item: BiliMessageItem) -> Bool {
        item.isUnread && !readIDs.contains(item.id)
    }

    private func messageScroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                content()
            }
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await model.loadBiliMessages(force: true)
            // 刷新完成：一次 success 触感（不叠加）。
            MobileHaptics.refreshComplete()
        }
        .tint(Bili.pink)
    }

    // MARK: 三格入口（高 101）

    private var entries: some View {
        HStack(spacing: 0) {
            entryButton(symbol: "bubble.left.fill", tint: Color(hex: 0x74D5AA), title: "回复与@", label: "回复与@") {
                filter = .repliesAt
            }
            entryButton(symbol: "hand.thumbsup.fill", tint: Bili.pink, title: "收到喜欢", label: "收到喜欢") {
                filter = .likes
            }
            entryButton(symbol: "person.fill", tint: Color(hex: 0x6AC4ED), title: "新增粉丝", label: "新增粉丝") {
                showNewFollowers = true
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 9)
        .frame(height: 91, alignment: .top)
    }

    private var entriesPlaceholder: some View {
        HStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Bili.canvasAlt(scheme))
                        .frame(width: 44, height: 44)
                    BiliMessageSkeletonBar(width: 48, height: 12)
                }
                .frame(width: 113)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 9)
        .frame(height: 91, alignment: .top)
    }

    private func entryButton(
        symbol: String,
        tint: Color,
        title: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Bili.entryFill(scheme))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 20, weight: .regular))
                            .foregroundStyle(tint)
                    }
                Text(title)
                    .appleFont(Apple.Typeface.meta)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 113)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: 系统通知行（列表首行）

    @ViewBuilder
    private var systemRow: some View {
        if let system = state.system {
            BiliMessageRow(
                item: system,
                isUnread: system.isUnread,
                showsDivider: !visibleRows.isEmpty
            ) {
                systemDetail = system
            }
        }
    }

    // MARK: 打开

    private func open(_ item: BiliMessageItem) {
        readIDs.insert(item.id)
        guard let destination = item.destination else {
            model.showToast("暂无可打开的内容")
            return
        }
        switch destination {
        case .video(let bvid):
            router.open(VideoItem(bvid: bvid))
        case .videoAID(let aid):
            guard !isResolvingVideo else { return }
            isResolvingVideo = true
            Task {
                defer { isResolvingVideo = false }
                if let bvid = await model.resolveVideoBVID(aid: aid) {
                    router.open(VideoItem(bvid: bvid))
                } else {
                    model.showToast("无法打开视频")
                }
            }
        case .season(let seasonID):
            selectedSeason = MobileAnimeRoute(seasonID: seasonID)
        case .external(let url):
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 会话行（行高 66）

private struct BiliMessageRow: View {
    let item: BiliMessageItem
    let isUnread: Bool
    let showsDivider: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.mobileSwipeRow) private var swipeRow

    var body: some View {
        Button {
            // 行已滑开时，第一次点击只收起（不误进会话）。
            if swipeRow.isOpen {
                swipeRow.close()
            } else {
                action()
            }
        } label: {
            HStack(alignment: .center, spacing: Apple.Metric.Grid.md) {
                // 未读项左侧 8 圆点（`accent`）。
                if isUnread {
                    Circle()
                        .fill(Apple.accent(scheme))
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                }

                avatar

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Apple.Metric.Grid.sm) {
                        Text(item.name)
                            .appleFont(Apple.Typeface.cardTitle)
                            .foregroundStyle(Apple.label(scheme))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: Apple.Metric.Grid.xs)
                        Text(MobileFormatCache.relativeTime(item.time))
                            .appleFont(Apple.Typeface.meta)
                            .foregroundStyle(Apple.label3(scheme))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .frame(height: 22)
                    Text(item.summary)
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label2(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(height: 18, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Apple.Metric.pageMargin)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if showsDivider {
                    // 分隔线与卡片左右边距一致（同为 20）。
                    Rectangle()
                        .fill(Apple.sep(scheme))
                        .frame(height: 0.5)
                        .padding(.horizontal, Apple.Metric.separatorInset)
                }
            }
        }
        .buttonStyle(MobilePressStyle(scale: nil))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var avatar: some View {
        if item.kind == .system {
            Circle()
                .fill(Apple.accent(scheme))
                .frame(width: 40, height: 40)
                .overlay {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)
        } else {
            MobileCoverImage(url: item.avatarURL, fill: Bili.skeletonFill(scheme), displaySize: CGSize(width: 40, height: 40))
                .frame(width: 40, height: 40)
                .clipShape(Circle())
                .accessibilityHidden(true)
        }
    }

    private var accessibilityText: String {
        let time: String
        if item.time > 0 {
            let date = Date(timeIntervalSince1970: TimeInterval(item.time))
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "M月d日 HH:mm"
            time = f.string(from: date)
        } else {
            time = ""
        }
        var parts: [String] = []
        if isUnread { parts.append("未读") }
        parts.append(item.name)
        parts.append(item.summary)
        if !time.isEmpty { parts.append(time) }
        return parts.joined(separator: "，")
    }
}

// MARK: - 骨架

private struct BiliMessageSkeleton: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { _ in
                HStack(spacing: 12) {
                    Circle()
                        .fill(Bili.skeletonFill(scheme))
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 8) {
                        BiliMessageSkeletonBar(width: 132, height: 14)
                        BiliMessageSkeletonBar(width: 215, height: 14)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .frame(height: 66)
            }
        }
    }
}

private struct BiliMessageSkeletonBar: View {
    let width: CGFloat
    let height: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Bili.skeletonFill(scheme))
            .frame(width: width, height: height)
    }
}

// MARK: - 状态（空 / 错 / 未登录）

struct BiliMessageStateView: View {
    let icon: String
    let title: String
    let message: String?
    let actionTitle: String?
    let action: (() -> Void)?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(Bili.ink3(scheme))
                .frame(height: 40)
            Text(title)
                .biliFont(.rowName(false))
                .foregroundStyle(Bili.ink2(scheme))
            if let message {
                Text(message)
                    .biliFont(.sub12)
                    .foregroundStyle(Bili.ink3(scheme))
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .biliFont(.tag13)
                        .foregroundStyle(.white)
                        .frame(width: 88, height: 32)
                        .background(Bili.pink, in: Capsule())
                        .frame(width: 88, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }
}

// MARK: - 系统通知轻量页

private struct BiliSystemMessagePage: View {
    let item: BiliMessageItem
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("系统通知")
                    .biliFont(.pageTitle)
                    .foregroundStyle(Bili.ink(scheme))
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Apple.label2(scheme))
                            .frame(width: Apple.Metric.hitArea, height: Apple.Metric.hitArea)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("返回")
                    Spacer()
                }
            }
            .padding(.horizontal, 4)
            .frame(height: 44)
            .padding(.top, 9)
            .padding(.bottom, 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let title = item.systemTitle, !title.isEmpty {
                        Text(title)
                            .biliFont(.pageTitle)
                            .foregroundStyle(Bili.ink(scheme))
                    }
                    Text(item.summary)
                        .biliFont(.postBody)
                        .foregroundStyle(Bili.ink(scheme))
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .scrollIndicators(.hidden)
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - 新增粉丝（入口位 + 空态页，规格 §5）

private struct BiliNewFollowersPage: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("新增粉丝")
                    .biliFont(.pageTitle)
                    .foregroundStyle(Bili.ink(scheme))
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Apple.label2(scheme))
                            .frame(width: Apple.Metric.hitArea, height: Apple.Metric.hitArea)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("返回")
                    Spacer()
                }
            }
            .padding(.horizontal, 4)
            .frame(height: 44)
            .padding(.top, 9)
            .padding(.bottom, 2)

            BiliMessageStateView(
                icon: "person.2",
                title: "暂无新增粉丝",
                message: "在「我的 · 粉丝」可以看到完整粉丝列表",
                actionTitle: nil,
                action: nil
            )
            .padding(.top, 160)
            Spacer(minLength: 0)
        }
        .background(Bili.canvas(scheme).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}
