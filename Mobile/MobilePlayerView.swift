import AVKit
import SwiftUI
import UIKit

/// 播放页的两个内容区（规格 §1.1）：简介与评论互斥显示。
enum PlayerInfoTab {
    case intro
    case comments
}

struct MobilePlayerView: View {
    let video: VideoItem

    @Environment(AppModel.self) private var model
    @Environment(MobileRouter.self) private var router
    @Environment(\.colorScheme) private var scheme
    @State private var isTitleExpanded = false
    /// 简介是否展开。
    @State private var isDescExpanded = false
    /// 简介 / 评论：两个内容区互斥显示（规格 §1.1）。
    @State private var infoTab: PlayerInfoTab = .intro
    /// 评论输入（规格 §1.2）。
    @State private var commentText = ""
    @State private var replyTarget: VideoComment?
    @FocusState private var isCommentFieldFocused: Bool
    /// 等待状态机：简介区 / 评论区各一个（设计规格 §2）。
    @State private var detailWait = MobileWaitMachine()
    @State private var commentWait = MobileWaitMachine()
    /// 视图自己发起的加载：重试时先作废上一次（取消任务 + 等它结束），再发新的。
    @State private var watchPageTask: Task<Void, Never>?
    @State private var commentTask: Task<Void, Never>?
    /// 分享 / 更多弹层（规格 §3）：控制层「更多」与操作栏「分享」共用一个 sheet。
    @State private var presentedSheet: PlayerSheet?
    /// 画面填充（D1 捏合）从播控层提到页面，弹层里也能切。
    @State private var isFill = false
    @State private var ownerFans: Int?
    @State private var ownerVideos: Int?
    /// Owned here so the progress line under the video can read it.
    @State private var playback = MobilePlaybackController()
    /// D2: scrub-bar frames for this video.
    @State private var thumbnails = VideoThumbnails()
    /// Rotation is the app's own: the sheet rotates, and the video takes the
    /// whole screen while the phone is sideways (#7 rework).
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// Pulling the picture down moves the page toward the exit; no button sits
    /// on the video any more.
    @State private var dismissOffset: CGFloat = 0
    /// 减弱动态效果时，播放页用淡出而不是位移离场。
    @State private var isPageFading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// DLNA casting: discovery, the session, and the sheet that drives them.
    @State private var cast = MobileCastController()

    private var isLandscape: Bool { verticalSizeClass == .compact }

    /// 页面能弹出的 sheet：分享·更多弹层与投屏弹层（同一时刻只会有一个）。
    private enum PlayerSheet: String, Identifiable {
        case share
        case cast
        var id: String { rawValue }
    }

    var body: some View {
        ZStack(alignment: .top) {
            // The strip above the video (status bar / Dynamic Island area) is
            // black, not page background.
            Color.black
                .ignoresSafeArea()
            page
                .offset(y: dismissOffset)
                // The page recedes as it is pulled away, so the drag reads as
                // "this screen is leaving", not "the video is moving".
                .scaleEffect(max(1 - dismissOffset / 4_000, 0.9))
                // 减弱动态效果：没有位移，只淡出。
                .opacity(isPageFading ? 0 : 1)
        }
        .statusBarHidden(isLandscape)
        .onAppear { MobileOrientation.shared.setAllowsLandscape(true) }
        .onDisappear { MobileOrientation.shared.setAllowsLandscape(false) }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarBackButtonHidden(true)
        .task(id: video.bvid) {
            #if DEBUG
            btbDebugLog("detail: task bvid=\(video.bvid)")
            #endif
            infoTab = .intro
            commentText = ""
            replyTarget = nil
            cast.attach(core: model.core)
            playback.onStopCast = {
                Task { await cast.stop(playback: playback) }
            }
            ownerFans = nil
            ownerVideos = nil
            model.openVideo(video)
            await playback.load(video: video, model: model)
            await model.loadDownloads()
            await model.loadWatchPage(for: video, force: true)
            if let mid = model.detail?.owner?.mid ?? video.ownerMid {
                async let statTask = model.fetchUPStat(mid: mid)
                async let cardTask = model.fetchUPCard(mid: mid)
                let (stat, card) = await (statTask, cardTask)
                if model.detailBVID == video.bvid {
                    ownerFans = stat?.follower
                    ownerVideos = card?.archiveCount
                }
            }
        }
        .onChange(of: playback.duration, initial: true) { _, seconds in
            guard seconds > 0 else { return }
            let cid = playback.resolved?.cid ?? video.cid.map(Int64.init)
            Task {
                await thumbnails.prepare(
                    core: model.core,
                    bvid: video.bvid,
                    cid: cid,
                    duration: seconds
                )
            }
        }
        .onDisappear {
            #if DEBUG
            btbDebugLog("detail: disappear bvid=\(video.bvid)")
            #endif
            // The TV stream is served through this process, so leaving the page
            // ends the session rather than leaving the phone holding it.
            if cast.hasTarget {
                let target = cast
                Task { await target.stop(playback: playback) }
            }
            model.closeVideo(bvid: video.bvid)
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .share:
                MobilePlayerShareSheet(
                    video: video,
                    detail: detail,
                    playback: playback,
                    onCast: { openCastSheet() }
                )
                .environment(model)
                // 半屏 sheet：顶圆角 8 + 自绘拖拽条（系统的拖拽条藏掉）。
                .presentationDetents([.fraction(0.62)])
                .presentationBackground(.clear)
                .presentationDragIndicator(.hidden)
            case .cast:
                MobileCastSheet(
                    video: video,
                    playback: playback,
                    cast: cast
                ) {
                    presentedSheet = nil
                }
            }
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            // Pinned straight under the Dynamic Island: the black above it is
            // the status-bar strip, and the progress line hugs its bottom edge.
            MobileVideoPlayer(
                video: video,
                playback: playback,
                thumbnails: thumbnails,
                fillsScreen: isLandscape,
                isFill: $isFill,
                dismissOffset: $dismissOffset,
                onDismiss: { closePlayer(animated: true) },
                onCast: { openCastSheet() },
                onOpenShareSheet: { presentedSheet = .share }
            )
            .background(Color.black)

            if !isLandscape {
                videoDetails
            }
        }
        .background(Apple.bg(scheme))
    }

    /// Leaves the page and ends the playback with it: no audio keeps running
    /// behind the home feed, no floating window.
    ///
    /// - Parameter animated: 跟手下滑收起时为 true。减弱动态效果下改成淡出，
    ///   不做位移（规格 §6）。
    private func closePlayer(animated: Bool = false) {
        if animated, reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) { isPageFading = true }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 260_000_000)
                finishClose()
            }
            return
        }
        finishClose()
    }

    private func finishClose() {
        playback.stop()
        model.closeVideo(bvid: video.bvid)
        router.dismiss()
    }

    /// 简介区与评论区互斥（规格 §1.1）：视频区常驻在上方，切 tab 不重建它，
    /// 播放不会被打断。
    private var videoDetails: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                infoTabs
                if infoTab == .intro {
                    introSection
                } else {
                    commentsSection
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(Apple.bg(scheme))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            commentInputInset
        }
        .mobileWait(
            pending: model.isLoadingDetail,
            failed: model.detailError != nil,
            machine: detailWait
        )
        .mobileOfflineBanner()
    }

    /// 简介区：UP 行 + 标题 + 数据行 + 操作栏 + 相关推荐。
    private var introSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if detailWait.phase == .failed {
                if detail == nil {
                    // 信息区加载失败：统一的失败态 + 「重试」（下方元信息照常显示）。
                    MobileFailureState { retryWatchPage() }
                        .padding(.vertical, 12)
                } else {
                    // 已经有旧数据：失败只是一条轻提示，不清空内容。
                    MobileFailureBanner { retryWatchPage() }
                }
            }
            titleSection
            statsRow
            ownerRow
            descSection
            actionSection
            relatedSection
        }
    }

    /// 「重试」：立刻回到骨架态，并作废上一次还挂着的请求（取消 + 等它结束），
    /// 再发一个新的，不会叠请求。
    private func retryWatchPage() {
        detailWait.retry()
        let previous = watchPageTask
        watchPageTask = Task { @MainActor in
            previous?.cancel()
            await previous?.value
            // 已经被更新的一次重试作废了：不再发请求。
            guard !Task.isCancelled else { return }
            // 旧请求留下的错误丢掉：新的请求说了算。
            model.detailError = nil
            await model.loadWatchPage(for: video, force: true)
        }
    }

    /// 投屏弹层：从分享·更多弹层里点「投屏」进来时，先把那个 sheet 收掉。
    private func openCastSheet() {
        presentedSheet = nil
        Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            presentedSheet = .cast
        }
    }

    private var detail: VideoInfoData? {
        model.detailBVID == video.bvid ? model.detail : nil
    }

    private var displayTitle: String {
        if let title = detail?.title, !title.isEmpty { return title }
        return video.title
    }

    // MARK: - 简介 / 评论条

    private var commentsTabTitle: String {
        model.commentTotal > 0 ? "评论 \(MobileFormat.count(model.commentTotal))" : "评论"
    }

    /// 简介 / 评论 tab（规格 §1.1）：选中项 `pink` + 20×3 圆角 2 下划线。
    private var infoTabs: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                infoTabButton("简介", selected: infoTab == .intro) {
                    selectInfoTab(.intro)
                }
                commentTabButton(selected: infoTab == .comments) {
                    selectInfoTab(.comments)
                }
                .padding(.leading, 34)
                Spacer(minLength: 0)
                danmakuToggle
            }
            .padding(.leading, 16)
            // 弹幕开关圆底 38、右缘距屏 12：按钮 44 宽内圆居中 → 44-38=6，右内缩 3 + 9 = 12。
            .padding(.trailing, 9)
            .frame(height: 44)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Apple.sep(scheme))
                .frame(height: 0.5)
        }
    }

    /// 切 tab：只换内容区，视频区不动，播放不中断。
    private func selectInfoTab(_ tab: PlayerInfoTab) {
        guard infoTab != tab else { return }
        withAnimation(BtbMotion.snappy) { infoTab = tab }
        if tab == .comments {
            loadCommentsIfNeeded()
        }
    }

    /// 首次进入评论 tab 自动拉评论；已经在加载 / 已经有了就不再拉一次。
    private func loadCommentsIfNeeded() {
        guard !model.isLoadingComments, model.comments.isEmpty else { return }
        Task { await model.reloadComments() }
    }

    private func infoTabButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .appleFont(Apple.Typeface.body)
                .foregroundStyle(selected ? Apple.accent(scheme) : Apple.label2(scheme))
                .frame(height: 44)
                .overlay(alignment: .bottom) {
                    if selected {
                        tabUnderline
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 「评论 1.2万」：名字 15，数字 12（规格 §1.1）。
    private func commentTabButton(selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("评论")
                    .appleFont(Apple.Typeface.body)
                    .foregroundStyle(selected ? Apple.accent(scheme) : Apple.label2(scheme))
                if model.commentTotal > 0 {
                    Text(MobileFormat.count(model.commentTotal))
                        .appleFont(Apple.Typeface.meta)
                        .monospacedDigit()
                        .foregroundStyle(selected ? Apple.accent(scheme) : Apple.label3(scheme))
                }
            }
            .frame(height: 44)
            .overlay(alignment: .bottom) {
                if selected {
                    tabUnderline
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 选中 tab 下的 20×3 圆角 2 下划线。
    private var tabUnderline: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(Apple.accent(scheme))
            .frame(width: 20, height: 3)
    }

    private var danmakuToggle: some View {
        Button {
            playback.danmakuEnabled.toggle()
        } label: {
            ZStack {
                Circle()
                    .fill(Apple.cardInset(scheme))
                    .frame(width: 38, height: 38)
                BiliDanmakuIcon()
                    .foregroundStyle(playback.danmakuEnabled ? Apple.label2(scheme) : Apple.label3(scheme))
                    .frame(width: 24, height: 24)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: playback.danmakuEnabled)
        .accessibilityLabel("弹幕开关")
        .accessibilityValue(playback.danmakuEnabled ? "开" : "关")
    }

    // MARK: - UP 行

    private var ownerRow: some View {
        HStack(spacing: Apple.Metric.Grid.md) {
            Button {
                guard let mid = ownerMid else { return }
                router.pushUP(MobileUPRoute(mid: mid, name: ownerName, avatarURL: ownerAvatar))
            } label: {
                AvatarView(url: ownerAvatar, size: 40)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(ownerMid == nil)
            .accessibilityLabel("UP主 \(ownerName)")

            VStack(alignment: .leading, spacing: 2) {
                Text(ownerName)
                    .appleFont(Apple.Typeface.cardTitle)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(ownerSubline)
                    .appleFont(Apple.Typeface.meta)
                    .foregroundStyle(Apple.label3(scheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: Apple.Metric.Grid.sm)

            followButton
        }
        .padding(.horizontal, Apple.Metric.pageMargin)
        .padding(.top, Apple.Metric.Grid.sm)
        .padding(.bottom, Apple.Metric.Grid.sm)
    }

    private var ownerSubline: String {
        if let mid = ownerMid, let up = model.activeUP, up.mid == mid, up.follower > 0 || up.archiveCount > 0 {
            return "\(MobileFormat.count(up.follower))粉丝 · \(MobileFormat.count(up.archiveCount))视频"
        }
        guard let fans = ownerFans, let videos = ownerVideos else { return "UP主" }
        return "\(MobileFormat.count(fans))粉丝 · \(MobileFormat.count(videos))视频"
    }

    private var followed: Bool { model.relation?.attention == true }

    private var followButton: some View {
        Button {
            if model.hasAccount {
                Task { await model.toggleFollow() }
            } else {
                model.presentLogin(reason: LoginCopy.followUP)
            }
        } label: {
            HStack(spacing: 3) {
                if !followed {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(followed ? "已关注" : "关注")
                    .appleFont(Apple.Typeface.body)
            }
            .foregroundStyle(followed ? Apple.label2(scheme) : Color.white)
            .padding(.leading, followed ? 14 : 12)
            .padding(.trailing, 14)
            .frame(height: 24)
            .background {
                if followed {
                    Capsule()
                        .fill(Color.clear)
                        .overlay(Capsule().strokeBorder(Apple.label2(scheme), lineWidth: 1))
                } else {
                    Capsule().fill(Apple.accent(scheme))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(BtbPressableStyle(scale: 0.96, haptic: false))
        .accessibilityLabel(followed ? "已关注" : "关注")
    }

    private var ownerMid: Int64? {
        model.detail?.owner?.mid ?? video.ownerMid
    }

    private var ownerName: String {
        if let name = detail?.owner?.name, !name.isEmpty { return name }
        return video.ownerName.isEmpty ? "UP主" : video.ownerName
    }

    private var ownerAvatar: URL? {
        MediaURL.normalize(detail?.owner?.face) ?? video.ownerFaceURL
    }

    // MARK: - 标题

    /// 标题 `cardTitle` 17/22，多行（批 B §2.7）。
    private var titleSection: some View {
        HStack(alignment: .top, spacing: Apple.Metric.Grid.sm) {
            Text(displayTitle)
                .appleFont(Apple.Typeface.cardTitle)
                .foregroundStyle(Apple.label(scheme))
                .lineLimit(isTitleExpanded ? nil : 3)
                .multilineTextAlignment(.leading)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                withAnimation(BtbMotion.snappy) { isTitleExpanded.toggle() }
            } label: {
                Image(systemName: isTitleExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 16))
                    .foregroundStyle(Apple.label3(scheme))
                    .frame(width: Apple.Metric.hitArea, height: Apple.Metric.hitArea)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isTitleExpanded ? "收起标题" : "展开标题")
        }
        .padding(.horizontal, Apple.Metric.pageMargin)
        .padding(.top, Apple.Metric.Grid.sm)
        .padding(.bottom, Apple.Metric.Grid.xs)
    }

    // MARK: - 数据行

    private static let publishDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter
    }()

    private var viewsCount: Int {
        detail?.stat?.view ?? video.viewCount
    }

    private var danmakuCount: Int {
        detail?.stat?.danmaku ?? video.danmakuCount
    }

    private var publishDateText: String? {
        if let date = detail?.publishedAt ?? video.publishedAt {
            return Self.publishDateFormatter.string(from: date)
        }
        let ago = detail?.publishedAgoText ?? video.publishedAgoText
        return ago.isEmpty ? nil : ago
    }

    /// 数据行 `meta` 12/16 `label3`：「播放量 · 弹幕 · 收藏于…」（批 B §2.7）。
    private var statsRow: some View {
        HStack(spacing: Apple.Metric.Grid.xs) {
            if viewsCount > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12))
                    Text(MobileFormat.count(viewsCount))
                }
            }
            if danmakuCount > 0 {
                HStack(spacing: 3) {
                    BiliDanmakuIcon()
                        .frame(width: 12, height: 12)
                    Text(MobileFormat.count(danmakuCount))
                }
            }
            if let favoriteCount {
                Text("收藏 \(MobileFormat.count(favoriteCount))")
            }
            if let publishDateText {
                Text(publishDateText)
            }
        }
        .appleFont(Apple.Typeface.meta)
        .monospacedDigit()
        .foregroundStyle(Apple.label3(scheme))
        .lineLimit(1)
        .truncationMode(.tail)
        .padding(.horizontal, Apple.Metric.pageMargin)
        .padding(.bottom, Apple.Metric.Grid.sm)
    }

    /// 收藏数（数据行里的「收藏 N」）。
    private var favoriteCount: Int? {
        guard let favorite = detail?.stat?.favorite, favorite > 0 else { return nil }
        return favorite
    }

    /// 简介 `body` 15/20，最多 4 行 + 「展开」（批 B §2.7）。
    private var descSection: some View {
        let text = descText
        return Group {
            if text.isEmpty {
                EmptyView()
            } else {
                VStack(alignment: .leading, spacing: Apple.Metric.Grid.xs) {
                    Text(text)
                        .appleFont(Apple.Typeface.body)
                        .foregroundStyle(Apple.label2(scheme))
                        .lineLimit(isDescExpanded ? nil : 4)
                        .multilineTextAlignment(.leading)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if isDescExpanded {
                        Button {
                            withAnimation(BtbMotion.snappy) { isDescExpanded = false }
                        } label: {
                            Text("收起")
                                .appleFont(Apple.Typeface.meta)
                                .foregroundStyle(Apple.accent(scheme))
                                .frame(minHeight: Apple.Metric.hitArea)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            withAnimation(BtbMotion.snappy) { isDescExpanded = true }
                        } label: {
                            Text("展开")
                                .appleFont(Apple.Typeface.meta)
                                .foregroundStyle(Apple.accent(scheme))
                                .frame(minHeight: Apple.Metric.hitArea)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .opacity(descNeedsExpand ? 1 : 0)
                        .allowsHitTesting(descNeedsExpand)
                    }
                }
                .padding(.horizontal, Apple.Metric.pageMargin)
                .padding(.bottom, Apple.Metric.Grid.sm)
            }
        }
    }

    /// 简介文案。
    private var descText: String {
        (detail?.desc ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 简介是否超过 4 行（粗判：超过 120 个字符就当作需要展开）。
    private var descNeedsExpand: Bool {
        descText.count > 120
    }

    // MARK: - 操作栏

    private var actionSection: some View {
        VStack(spacing: 0) {
            MobileVideoActionBar(
                video: video,
                detail: detail,
                playback: playback,
                onShare: { presentedSheet = .share }
            )
            Rectangle()
                .fill(Apple.cardInset(scheme))
                .frame(maxWidth: .infinity)
                .frame(height: 6)
        }
    }

    // MARK: - 评论

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            commentsHeader
            commentsBody
                .padding(.top, 8)
        }
        .padding(.top, 12)
        .padding(.horizontal, 16)
        .mobileWait(
            pending: model.isLoadingComments && model.comments.isEmpty,
            failed: model.commentsError != nil,
            machine: commentWait
        )
    }

    private var commentsHeader: some View {
        HStack {
            Text(commentsTabTitle)
                .appleFont(Apple.Typeface.cardTitle)
                .foregroundStyle(Apple.label(scheme))

            Spacer(minLength: 0)

            Menu {
                Button {
                    Task { await model.setCommentSort(0) }
                } label: {
                    if model.commentSort == 0 {
                        Label(PlayerCopy.commentSortHot, systemImage: "checkmark")
                    } else {
                        Text(PlayerCopy.commentSortHot)
                    }
                }
                Button {
                    Task { await model.setCommentSort(1) }
                } label: {
                    if model.commentSort == 1 {
                        Label(PlayerCopy.commentSortLatest, systemImage: "checkmark")
                    } else {
                        Text(PlayerCopy.commentSortLatest)
                    }
                }
            } label: {
                Text(PlayerCopy.commentSortTitle)
                    .appleFont(Apple.Typeface.caption)
                    .foregroundStyle(Apple.label3(scheme))
                    .frame(height: 26)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(PlayerCopy.commentSortLabel)
        }
        .frame(height: 26)
    }

    @ViewBuilder
    private var commentsBody: some View {
        switch commentWait.phase {
        case .failed:
            if model.comments.isEmpty {
                MobileFailureState { retryComments() }
            } else {
                // 已经有旧评论：失败只是一条轻提示，不清空列表。
                VStack(alignment: .leading, spacing: 0) {
                    MobileFailureBanner { retryComments() }
                    commentsList
                    commentFooter
                }
            }
        case .skeleton:
            commentSkeleton
        case .waiting:
            Color.clear.frame(height: 40)
        case .idle:
            if model.comments.isEmpty {
                commentEmptyState
            } else {
                commentsList
                commentFooter
            }
        }
    }

    /// 「重试」：立刻回到骨架态，并作废上一次还挂着的请求（取消 + 等它结束），
    /// 再发一个新的，不会叠请求。
    ///
    /// 界面超时阈值（`MobileWaitState.timeout`）≥ 内核单请求超时，所以正常情况下
    /// 能走到失败态时上一次请求已经结束。
    private func retryComments() {
        commentWait.retry()
        let previous = commentTask
        commentTask = Task { @MainActor in
            previous?.cancel()
            await previous?.value
            // 已经被更新的一次重试作废了：不再发请求。
            guard !Task.isCancelled else { return }
            // 旧请求留下的错误丢掉：新的请求说了算。
            model.commentsError = nil
            await model.reloadComments()
        }
    }

    private var commentSkeleton: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(Bili.skeletonFill(scheme))
                        .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 96, height: 12)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 200, height: 14)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Bili.skeletonFill(scheme))
                            .frame(width: 160, height: 14)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .redacted(reason: .placeholder)
    }

    private var commentEmptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 32))
                .foregroundStyle(Apple.label3(scheme))
            Text(PlayerCopy.commentsEmptyTitle)
                .font(.system(size: 13))
                .foregroundStyle(Apple.label3(scheme))
            Button {
                if model.hasAccount {
                    isCommentFieldFocused = true
                } else {
                    model.presentLogin()
                }
            } label: {
                Text(PlayerCopy.commentsEmptyAction)
                    .font(.system(size: 13))
                    .foregroundStyle(Apple.accent(scheme))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 96)
    }

    private var commentsList: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(model.comments) { comment in
                MobileCommentRow(
                    comment: comment,
                    isEnabled: model.hasAccount,
                    onLike: {
                        Task { await model.toggleCommentLike(comment) }
                    },
                    onReply: {
                        beginReply(to: comment)
                    }
                )
            }
        }
    }

    /// 点「回复」：没有线程页，就把这条根评论设为回复目标并聚焦输入框。
    private func beginReply(to comment: VideoComment) {
        guard model.hasAccount else {
            model.presentLogin()
            return
        }
        replyTarget = comment
        isCommentFieldFocused = true
    }

    private var commentFooter: some View {
        InfiniteScrollFooter(
            isLoading: model.isLoadingComments,
            hasMore: model.comments.count < model.commentTotal,
            failed: model.commentsError != nil,
            endText: PlayerCopy.commentNoMore
        ) {
            Task { await model.loadMoreComments() }
        }
    }

    // MARK: - 底部输入栏

    /// 评论 tab 底部吸底的一条：已登录是输入栏，未登录是「登录 / 查看更多评论」。
    @ViewBuilder
    private var commentInputInset: some View {
        if infoTab == .comments {
            if model.hasAccount {
                commentInputBar
            } else {
                loggedOutCommentPrompt
            }
        }
    }

    private var loggedOutCommentPrompt: some View {
        Button {
            model.presentLogin()
        } label: {
            HStack(spacing: 6) {
                Text("登录")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Apple.accent(scheme))
                Text("查看更多评论")
                    .font(.system(size: 15))
                    .foregroundStyle(Apple.label(scheme))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Apple.bg(scheme))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Apple.sep(scheme))
                    .frame(height: 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var commentInputBar: some View {
        HStack(spacing: 8) {
            AvatarView(url: model.activeAccount?.avatarURL, size: 32)

            HStack(spacing: 6) {
                TextField(commentPlaceholder, text: $commentText, axis: .vertical)
                    .appleFont(Apple.Typeface.caption)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(1...3)
                    .focused($isCommentFieldFocused)
                    .accessibilityLabel(PlayerCopy.commentInputLabel)

                if replyTarget != nil {
                    Button {
                        replyTarget = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Apple.label3(scheme))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("取消回复")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(
                Apple.cardInset(scheme),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )

            sendButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Apple.bg(scheme))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Apple.sep(scheme))
                .frame(height: 0.5)
        }
    }

    private var commentPlaceholder: String {
        if let replyTarget {
            return "回复 \(replyTarget.author)"
        }
        return PlayerCopy.commentInputPlaceholder
    }

    private var canSendComment: Bool {
        !commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var sendButton: some View {
        Button {
            sendComment()
        } label: {
            ZStack {
                Circle()
                    .fill(canSendComment ? Apple.accent(scheme) : Apple.accent(scheme).opacity(0.3))
                    .frame(width: 32, height: 32)
                if model.isPostingComment {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!canSendComment || model.isPostingComment)
        .accessibilityLabel(PlayerCopy.commentSend)
    }

    private func sendComment() {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            let sent = await model.postComment(text, replyTo: replyTarget)
            if sent {
                commentText = ""
                replyTarget = nil
                isCommentFieldFocused = false
            }
        }
    }
    // MARK: - 相关推荐

    private var relatedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("相关推荐")
                    .appleFont(Apple.Typeface.cardTitle)
                    .foregroundStyle(Apple.label(scheme))
                Spacer(minLength: 0)
                Text("自动连播 ›")
                    .appleFont(Apple.Typeface.caption)
                    .foregroundStyle(Apple.label3(scheme))
            }
            .frame(height: 26)

            relatedBody
                .padding(.top, 8)
        }
        .padding(.top, Apple.Metric.Grid.md)
        .padding(.bottom, Apple.Metric.Grid.xl)
        .padding(.horizontal, Apple.Metric.pageMargin)
    }

    @ViewBuilder
    private var relatedBody: some View {
        if model.isLoadingRelated && model.relatedVideos.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
        } else if model.relatedVideos.isEmpty {
            Text("暂无相关推荐")
                .appleFont(Apple.Typeface.caption)
                .foregroundStyle(Apple.label3(scheme))
                .frame(maxWidth: .infinity)
                .frame(height: 64)
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(model.relatedVideos) { related in
                    MobileVideoLink(video: related) {
                        MobileVideoRow(video: related)
                    }
                }
            }
        }
    }
}

private struct MobileCommentRow: View {
    let comment: VideoComment
    /// 未登录时列表只读：赞 / 回复 / 更多 全部禁用。
    var isEnabled: Bool = true
    var onLike: (() -> Void)?
    var onReply: (() -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var isExpanded = false

    /// 举报理由（与 Mac 端同一套 reason code）。
    private let reportReasons: [(title: String, reason: Int)] = [
        ("垃圾广告", 1),
        ("色情低俗", 2),
        ("人身攻击", 3),
        ("引战", 4),
        ("其他", 7),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarView(url: comment.avatarURL, size: 32)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(comment.author)
                        .appleFont(Apple.Typeface.caption)
                        .foregroundStyle(Apple.label2(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(comment.timeText)
                        .appleFont(Apple.Typeface.meta)
                        .foregroundStyle(Apple.label3(scheme))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }

                message

                if !comment.replies.isEmpty {
                    replyPreview
                        .padding(.top, 8)
                }

                footer
                    .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(comment.author)，\(comment.message)，点赞 \(comment.likeCount)")
    }

    // MARK: - 正文（两行截断 + 展开全文）

    private var message: some View {
        VStack(alignment: .leading, spacing: 2) {
            // 评论正文 `body` 15/20，最多 3 行（展开后不限），批 B §1.3。
            Text(comment.message)
                .appleFont(Apple.Typeface.body)
                .foregroundStyle(Apple.label(scheme))
                .lineLimit(isExpanded ? nil : 3)
                .multilineTextAlignment(.leading)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)

            if canExpand {
                Button {
                    withAnimation(BtbMotion.snappy) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: Apple.Metric.Grid.xs) {
                        Text(isExpanded ? PlayerCopy.commentCollapse : PlayerCopy.commentExpand)
                            .appleFont(Apple.Typeface.meta)
                            .foregroundStyle(Apple.accent(scheme))
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12))
                            .foregroundStyle(Apple.accent(scheme))
                    }
                    .frame(minHeight: Apple.Metric.hitArea)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? PlayerCopy.commentCollapse : PlayerCopy.commentExpand)
            }
        }
    }

    /// 正文很长（超过两行）时才给「展开全文」。
    private var canExpand: Bool {
        comment.message.count > 40
    }

    // MARK: - 楼中楼预览（最多 2 条）

    private var replyPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(comment.replies.prefix(2))) { reply in
                HStack(alignment: .top, spacing: 6) {
                    AvatarView(url: reply.avatarURL, size: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reply.author)
                            .font(.system(size: 12))
                            .foregroundStyle(Apple.label2(scheme))
                            .lineLimit(1)
                        Text(reply.message)
                            .font(.system(size: 13))
                            .lineSpacing(6)
                            .foregroundStyle(Apple.label2(scheme))
                            .lineLimit(1)
                    }
                }
            }

            if comment.replyCount > comment.replies.count {
                Button {
                    onReply?()
                } label: {
                    Text(PlayerCopy.commentRepliesAll(comment.replyCount))
                        .font(.system(size: 13))
                        .foregroundStyle(Apple.label3(scheme))
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled)
                .accessibilityLabel(PlayerCopy.commentRepliesAll(comment.replyCount))
            }
        }
        .padding(.leading, 32)
    }

    // MARK: - 赞 / 回复

    private var footer: some View {
        HStack(spacing: 16) {
            Button {
                onReply?()
            } label: {
                Text(PlayerCopy.commentReply)
                    .appleFont(Apple.Typeface.caption)
                    .foregroundStyle(Apple.label3(scheme))
                    .frame(minWidth: Apple.Metric.hitArea, minHeight: Apple.Metric.hitArea)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.35)
            .accessibilityLabel(PlayerCopy.commentReply)

            Spacer(minLength: 0)

            Button {
                onLike?()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: comment.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .font(.system(size: 18, weight: .regular))
                    Text(MobileFormat.count(comment.likeCount))
                        .appleFont(Apple.Typeface.meta)
                        .monospacedDigit()
                }
                .foregroundStyle(comment.isLiked ? Apple.accent(scheme) : Apple.label3(scheme))
                .frame(minWidth: Apple.Metric.hitArea, minHeight: Apple.Metric.hitArea)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.35)
            .accessibilityLabel("点赞")
            .accessibilityValue("\(comment.likeCount)")

            Menu {
                Button {
                    UIPasteboard.general.string = comment.message
                } label: {
                    Label("复制评论", systemImage: "doc.on.doc")
                }
                ForEach(reportReasons, id: \.reason) { item in
                    Button("举报 · \(item.title)") {
                        Task { await model.reportComment(comment, reason: item.reason) }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14))
                    .foregroundStyle(Apple.label3(scheme))
                    .frame(width: 44, height: 30)
                    .contentShape(Rectangle())
            }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.35)
            .accessibilityLabel(PlayerCopy.commentMore)
        }
    }
}

struct MobileVideoRow: View {
    let video: VideoItem
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            thumbnail

            VStack(alignment: .leading, spacing: 5) {
                Text(video.title)
                    .appleFont(Apple.Typeface.cardTitle)
                    .foregroundStyle(Apple.label(scheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: Apple.Metric.Grid.xs) {
                    Image(systemName: "person")
                        .font(.system(size: 12))
                    Text(video.ownerName)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .appleFont(Apple.Typeface.caption)
                .foregroundStyle(Apple.label3(scheme))

                statsLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "ellipsis")
                .font(.system(size: 13))
                .foregroundStyle(Apple.label3(scheme))
                .frame(width: 20, alignment: .trailing)
                .padding(.top, 32)
        }
        .contentShape(Rectangle())
    }

    private var thumbnail: some View {
        RemoteImage(url: video.coverURL)
            .frame(width: 132, height: 74)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .resumeProgress(for: video.bvid, cornerRadius: 6)
            .overlay(alignment: .bottomTrailing) {
                let duration = MobileFormat.durationText(video.durationText)
                if !duration.isEmpty {
                    AppleDurationBadge(text: duration)
                }
            }
    }

    @ViewBuilder
    private var statsLine: some View {
        HStack(spacing: 8) {
            if video.viewCount > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10))
                    Text(MobileFormat.count(video.viewCount))
                }
            }
            if video.danmakuCount > 0 {
                HStack(spacing: 3) {
                    BiliDanmakuIcon()
                        .frame(width: 12, height: 12)
                    Text(MobileFormat.count(video.danmakuCount))
                }
            }
        }
        .appleFont(Apple.Typeface.meta)
        .monospacedDigit()
        .foregroundStyle(Apple.label3(scheme))
        .lineLimit(1)
        .truncationMode(.tail)
    }
}
struct MobileVideoPlayer: View {
    let video: VideoItem
    /// Owned by `MobilePlayerView`, shared with the progress line below the video.
    let playback: MobilePlaybackController
    /// D2: frames for the scrub preview.
    var thumbnails: VideoThumbnails?
    /// Landscape: the canvas takes the whole screen instead of its 16:9 slot.
    var fillsScreen = false
    /// D1: 画面填充（填充 / 适应），页面持有，弹层里也能切。
    @Binding var isFill: Bool
    /// How far the page has been pulled down toward closing.
    @Binding var dismissOffset: CGFloat
    var onDismiss: () -> Void
    /// Set by the player page so the settings sheet can open the cast sheet.
    var onCast: (() -> Void)? = nil
    /// 分享 · 更多弹层（控制层的「更多」与操作栏的「分享」共用一个 sheet）。
    var onOpenShareSheet: (() -> Void)? = nil

    @Environment(AppModel.self) private var model
    @Environment(MobileRouter.self) private var router

    var body: some View {
        let canvas = MobilePlayerCanvas(
            playback: playback,
            isFullscreen: fillsScreen,
            thumbnails: thumbnails,
            isFill: $isFill,
            dismissOffset: $dismissOffset,
            onDismiss: onDismiss,
            onCast: onCast,
            onOpenShareSheet: onOpenShareSheet
        ) {
            toggleFullscreen()
        }

        // One view either way, so turning the phone never tears the player
        // down and back up; only its frame changes.
        Group {
            if fillsScreen {
                canvas.ignoresSafeArea()
            } else {
                canvas.aspectRatio(16.0 / 9.0, contentMode: .fit)
            }
        }
        .background(.black)
        .task {
            playback.onRequestPlayNext = { next in
                if router.isPlayerPresented {
                    router.play(next)
                } else {
                    router.open(next)
                }
            }
        }
        .onDisappear {
            // Still the page's own video (a pushed UP page covered it): keep
            // playing. Otherwise the page is gone or now shows something else,
            // and this playback has to end with it (#8).
            if router.isPlayerPresented, router.rootVideo?.bvid == video.bvid {
                return
            }
            playback.stop()
        }
    }

    /// #7: turning the phone is the only way into fullscreen, and turning it
    /// back is the only way out. The button does the same thing by asking for
    /// the other orientation.
    private func toggleFullscreen() {
        requestVideoOrientation(fillsScreen ? .portrait : .landscapeRight)
    }
}

struct MobilePlayerCanvas: View {
    let playback: MobilePlaybackController
    var isFullscreen: Bool
    /// D2: scrub-bar frames; the preview draws inside the canvas so it stays
    /// above the video's own layer.
    var thumbnails: VideoThumbnails?
    /// D1: pinch switches the video between fit (letterboxed) and fill (cropped).
    @Binding var isFill: Bool
    @Binding var dismissOffset: CGFloat
    var onDismiss: () -> Void
    var onCast: (() -> Void)? = nil
    /// 分享 · 更多弹层。
    var onOpenShareSheet: (() -> Void)? = nil
    var onToggleFullscreen: () -> Void

    @Environment(AppModel.self) private var model
    @State private var showControls = true
    @State private var hideControlsTask: Task<Void, Never>?
    @State private var isComposerPresented = false
    /// 视频区的等待状态机（设计规格 §2 / §4）。
    @State private var wait = MobileWaitMachine()
    /// 手势层与 SwiftUI 层之间的共享状态（HUD、缩放胶囊、画面亮度）。
    @State private var overlay = PlayerOverlayState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black

            // The surface stays visible (not opacity 0): AVPlayerLayer only
            // reports `isReadyForDisplay` while it is actually rendering, and
            // the cover on top already hides the black frame.
            if let player = playback.player {
                VideoSurface(player: player, playback: playback, isFill: isFill)
            }

            // B2: the cached cover stands in for the first frame, then fades
            // into the video — no black flash while the stream spins up.
            if let cover = playback.video?.coverURL {
                RemoteImage(url: cover)
                    .opacity(playback.isReady ? 0 : 1)
                    .animation(BtbMotion.smooth, value: playback.isReady)
                    .allowsHitTesting(false)
            }

            PlayerGestureOverlay(
                playback: playback,
                showControls: $showControls,
                isFill: $isFill,
                dismissOffset: $dismissOffset,
                overlay: overlay,
                // #6 (revised): one tap only brings the controls in or out;
                // play / pause needs the deliberate double tap.
                onSingleTap: { handleSingleTap() },
                onDoubleTap: { zone in handleDoubleTap(zone) },
                onDismissPull: { pull in handleDismissPull(pull) },
                onDismissResult: { committed in handleDismissResult(committed) },
                onPinch: { magnification in handlePinch(magnification) },
                allowsDismissDrag: !isFullscreen,
                allowsEdgeDismiss: isFullscreen
            )
            .allowsHitTesting(!casting)

            // 画面亮度：只调视频这一层，不改屏幕亮度（规格 §2.2）。
            if overlay.videoBrightness < 0.999 {
                Color.black.opacity(1 - overlay.videoBrightness)
                    .allowsHitTesting(false)
            }

            if playback.danmakuEnabled, playback.isReady, !casting {
                DanmakuOverlay(
                    player: playback.player,
                    items: playback.visibleDanmaku,
                    isEnabled: true,
                    isPlaying: playback.isPlaying,
                    opacity: playback.danmakuOpacity,
                    speed: playback.danmakuSpeed,
                    fontScale: playback.danmakuFontScale
                )
            }

            if casting {
                castPanel
            }

            if let subtitle = playback.currentSubtitleText {
                VStack {
                    Spacer()
                    Text(subtitle)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(.horizontal, 24)
                        .padding(.bottom, showControls ? 78 : 26)
                }
                .allowsHitTesting(false)
            }

            // 视频区的三段式等待态（设计规格 §2 / §4）：
            // 0–400ms 不显示 → 400ms–超时 转圈 → 超时（或出错）切视频区失败态。
            if wait.phase == .skeleton {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
            }

            if wait.phase == .failed {
                // 黑底 + 白色失败态；不自动重试，等用户点「重试」。
                MobileVideoFailureState { retryVideo() }
                    .padding(.horizontal, 24)
            }

            if let next = playback.nextVideo, let countdown = playback.autoplayCountdown {
                autoplayCard(next: next, countdown: countdown)
            }

            // The Apple-style control layer (design spec
            // `design-player-controls-apple.md`): it floats over the picture
            // and takes no layout height.
            if playback.isReady, showControls, !playback.isPiPActive {
                nativeControls
                    .transition(.opacity)
            }

            // ±10 秒 / 亮度 / 音量 / 2 倍速 / 缩放胶囊的提示层：
            // 必须压在控制层**之上**，否则会被控制层的深色材质盖住。
            PlayerFeedbackLayer(overlay: overlay)
                .allowsHitTesting(false)
        }
        .clipped()
        .mobileWait(
            pending: playback.isLoading,
            failed: playback.errorMessage != nil,
            machine: wait
        )
        .onChange(of: playback.isReady) { _, ready in
            guard ready else { return }
            setControlsVisible(true)
            scheduleControlsHide()
        }
        .onChange(of: playback.isPlaying) { _, playing in
            if playing {
                scheduleControlsHide()
            } else {
                // 暂停：控制层保持显示，**不自动隐藏**（规格 §1.4）。
                hideControlsTask?.cancel()
                hideControlsTask = nil
                setControlsVisible(true)
            }
        }
        .onChange(of: playback.isScrubbing) { _, scrubbing in
            // 拖进度条时不自动隐藏；松手后重新计时（规格 §1.4）。
            if scrubbing {
                hideControlsTask?.cancel()
                hideControlsTask = nil
            } else {
                scheduleControlsHide()
            }
        }
        .onDisappear {
            hideControlsTask?.cancel()
            hideControlsTask = nil
        }
        .sheet(isPresented: $isComposerPresented) {
            MobileDanmakuComposer(playback: playback)
                .environment(model)
        }
    }

    /// The Apple-style control layer: top bar, one big play / pause button
    /// and the bottom line with the time and the three icons.
    private var nativeControls: some View {
        PlayerNativeControls(
            playback: playback,
            isFullscreen: isFullscreen,
            pictureBrightness: playback.pictureBrightness,
            onDismiss: onDismiss,
            onToggleFullscreen: onToggleFullscreen,
            onOpenShareSheet: {
                setControlsVisible(true)
                hideControlsTask?.cancel()
                onOpenShareSheet?()
            },
            onCast: onCast
        )
    }

    // MARK: - 控制层显隐与自动隐藏

    /// 控制层出现 200ms ease-out，隐藏 250ms ease-in；
    /// 减弱动态效果时**直接切换**（无过渡）。
    private func setControlsVisible(_ visible: Bool) {
        let animation: Animation? = reduceMotion
            ? nil
            : (visible ? MobileMotion.controlLayerIn : MobileMotion.controlLayerOut)
        withAnimation(animation) { showControls = visible }
    }

    /// 单击：立即切换控制层显隐（0 延迟），并从**单击生效那一刻**起算 1.6 秒。
    private func handleSingleTap() {
        guard playback.isReady else { return }
        let next = !showControls
        setControlsVisible(next)
        if next {
            scheduleControlsHide()
        } else {
            hideControlsTask?.cancel()
            hideControlsTask = nil
        }
    }

    /// 双击：在单击之上**叠加**反馈，不撤销单击已发生的行为。
    private func handleDoubleTap(_ zone: PlayerDoubleTapZone) {
        guard playback.isReady else { return }
        switch zone {
        case .rewind: playback.seekBy(-10)
        case .forward: playback.seekBy(10)
        case .toggle: playback.togglePlayback()
        }
        // 单击已经切换过一次控制层，这里不再切换，只把自动隐藏的计时重新起算。
        scheduleControlsHide()
    }

    /// 捏合：适应 / 填充，弹一下缩放提示胶囊。
    private func handlePinch(_ magnification: CGFloat) {
        guard playback.isReady else { return }
        let shouldFill = magnification > 1.05 ? true
            : (magnification < 0.95 ? false : !isFill)
        withAnimation(reduceMotion ? nil : MobileMotion.controlLayerIn) { isFill = shouldFill }
        overlay.showZoom(shouldFill ? "填充屏幕" : "适应屏幕")
        MobileHaptics.selection()
    }

    // MARK: - 跟手下滑收起

    /// 跟手：页面跟着手指走（减弱动态效果时只保留滑动手势，不位移）。
    private func handleDismissPull(_ pull: CGFloat) {
        guard !reduceMotion else { return }
        dismissOffset = pull
    }

    /// 抬手：按速度决定完成或弹回（spring 0.38 / 0.86）。
    private func handleDismissResult(_ committed: Bool) {
        if committed {
            if reduceMotion {
                // 减弱动态效果：改为淡入淡出（无位移跟手），仍可滑、仍可松手完成。
                onDismiss()
            } else {
                withAnimation(MobileMotion.dismissPanel) { dismissOffset = 1_000 }
                onDismiss()
            }
        } else {
            // 拖到一半松手：弹回。
            withAnimation(reduceMotion ? nil : MobileMotion.dismissPanel) { dismissOffset = 0 }
        }
    }

    /// 视频区「重试」：立刻回到转圈态，并重新解析一次。
    ///
    /// 界面超时阈值（`MobileWaitState.timeout`）≥ 内核单请求超时，所以能走到失败态
    /// 时上一次请求已经结束，不会叠一个请求；视频不自动重试，只等用户点。
    private func retryVideo() {
        wait.retry()
        Task { await playback.retry() }
    }

    /// The picture is on a TV: the phone shows the remote instead.
    private var casting: Bool { playback.isCasting || showFakeCast }

    /// DEBUG only: cast has to be checked against a real AirPlay route, which
    /// a simulator cannot provide. `-BTB_FAKE_CAST` draws the panel anyway.
    private var showFakeCast: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-BTB_FAKE_CAST")
        #else
        false
        #endif
    }

    /// The picture is on a TV, so the phone becomes the remote: where it is
    /// playing, and the one control that matters — bringing it back.
    private var castPanel: some View {
        VStack(spacing: 10) {
            Image(systemName: "airplayvideo")
                .font(.system(size: isFullscreen ? 40 : 30, weight: .light))
                .foregroundStyle(.white.opacity(0.92))

            Text(playback.castDeviceName.map { "正在投屏到 \($0)" } ?? "正在投屏")
                .font(.system(size: isFullscreen ? 17 : 14, weight: .semibold))
                .foregroundStyle(.white)

            if let title = playback.video?.title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
            }

            Button {
                playback.stopCasting()
            } label: {
                Text("停止投屏")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 34)
                    .background(.white.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        // The picture's own tap layer is off while casting, so the panel takes
        // over showing / hiding the controls — play and pause still drive the TV.
        .contentShape(Rectangle())
        .onTapGesture {
            setControlsVisible(!showControls)
            if showControls { scheduleControlsHide() } else { hideControlsTask?.cancel() }
        }
        .transition(.opacity)
    }

    private func autoplayCard(next: VideoItem, countdown: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("即将播放")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
            Text(next.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
            HStack(spacing: 12) {
                Text("\(countdown) 秒后自动播放")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.62))
                Spacer(minLength: 0)
                Button("取消") {
                    playback.cancelAutoplay()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                Button {
                    playback.cancelAutoplay()
                    playback.onRequestPlayNext?(next)
                } label: {
                    Text("立即播放")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(AppTheme.brand, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: 300)
        .background(.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func scheduleControlsHide() {
        hideControlsTask?.cancel()
        hideControlsTask = nil
        // 暂停时不计时；拖动进度条时不计时（松手后重新计时）。
        guard playback.isPlaying, !playback.isScrubbing, !isComposerPresented else { return }
        // 1.6 秒后自动隐藏：计时从**单击生效那一刻**起算。
        hideControlsTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled, playback.isPlaying, !playback.isScrubbing else { return }
            setControlsVisible(false)
        }
    }
}

@MainActor
func requestVideoOrientation(_ mask: UIInterfaceOrientationMask) {
    let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
        ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard let scene else { return }
    scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
}

extension UIApplication {
    func topViewController() -> UIViewController? {
        let scene = connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

private struct MobileDanmakuComposer: View {
    let playback: MobilePlaybackController

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isSending = false
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("发个弹幕…", text: $text, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)

                HStack {
                    Text("将显示在 \(MobileFormat.seconds(playback.currentTime))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        send()
                    } label: {
                        if isSending {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("发送")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .frame(height: 34)
                                .background(AppTheme.brand, in: Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(isSending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(16)
            .navigationTitle("发送弹幕")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(210)])
        .onAppear { isFocused = true }
    }

    private func send() {
        guard model.hasAccount else {
            model.presentLogin()
            dismiss()
            return
        }
        Task {
            isSending = true
            let sent = await playback.sendDanmaku(text)
            isSending = false
            if sent { dismiss() }
        }
    }
}

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    var playback: MobilePlaybackController?
    /// `true` crops to fill the frame instead of letterboxing (D1 pinch).
    var isFill: Bool = false

    func makeUIView(context: Context) -> VideoSurfaceView {
        let view = VideoSurfaceView()
        view.onLayerReady = { layer in
            playback?.attach(playerLayer: layer)
        }
        view.onLayerReadyForDisplay = {
            playback?.markSurfaceReady()
        }
        view.player = player
        view.isFill = isFill
        return view
    }

    func updateUIView(_ view: VideoSurfaceView, context: Context) {
        view.onLayerReady = { layer in
            playback?.attach(playerLayer: layer)
        }
        view.onLayerReadyForDisplay = {
            playback?.markSurfaceReady()
        }
        if view.player !== player {
            view.player = player
        }
        view.isFill = isFill
        view.notifyLayerReady()
    }
}

final class VideoSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var onLayerReady: ((AVPlayerLayer) -> Void)?
    /// Fires once the layer has a decoded frame to present (B2 first frame).
    var onLayerReadyForDisplay: (() -> Void)?

    private var readyObservation: NSKeyValueObservation?
    private var reportedReadyForDisplay = false

    private var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    var player: AVPlayer? {
        get { playerLayer.player }
        set {
            playerLayer.player = newValue
            observeDisplayReadiness()
            notifyLayerReady()
        }
    }

    /// D1: pinch switches between fit and fill.
    var isFill: Bool = false {
        didSet {
            guard oldValue != isFill else { return }
            playerLayer.videoGravity = isFill ? .resizeAspectFill : .resizeAspect
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        notifyLayerReady()
    }

    private func observeDisplayReadiness() {
        readyObservation?.invalidate()
        readyObservation = nil
        reportedReadyForDisplay = false
        #if DEBUG
        btbDebugLog("surface: observe player=\(playerLayer.player != nil) window=\(window != nil) ready=\(playerLayer.isReadyForDisplay)")
        #endif
        readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            #if DEBUG
            btbDebugLog("surface: kvo ready=\(layer.isReadyForDisplay) window=\(layer.superlayer != nil)")
            #endif
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor [weak self] in
                guard let self, !self.reportedReadyForDisplay else { return }
                self.reportedReadyForDisplay = true
                self.onLayerReadyForDisplay?()
            }
        }
    }

    func notifyLayerReady() {
        guard window != nil, playerLayer.player != nil else { return }
        onLayerReady?(playerLayer)
    }
}
