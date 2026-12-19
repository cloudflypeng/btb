import SwiftUI

/// Fixed 6-icon action bar under the video details (spec §4): like / coin /
/// favorite / watch later / download / share. Icons only, no counts or labels.
struct MobileVideoActionBar: View {
    let video: VideoItem
    let detail: VideoInfoData?
    let playback: MobilePlaybackController
    /// 「分享」调起播放页的分享·更多弹层（规格 §3）；不给时回落到系统分享。
    var onShare: (() -> Void)? = nil

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    @State private var isTriplePressing = false
    @State private var isPressingLike = false
    @State private var tripleTick = 0

    private let downloadQualities = [127, 126, 125, 120, 116, 112, 80, 74, 64, 32, 16]

    var body: some View {
        HStack(spacing: 0) {
            likeButton
            coinMenu
            favoriteMenu
            watchLaterButton
            downloadAction
            shareLink
        }
        // 等宽六格：353 ÷ 6 ≈ 58.8，页面左右边距 20。
        .padding(.horizontal, Apple.Metric.pageMargin)
        .padding(.top, Apple.Metric.Grid.xs)
        .padding(.bottom, Apple.Metric.Grid.md)
        .sensoryFeedback(.impact(weight: .medium), trigger: tripleTick)
        // C4: quiet confirmation for the actions that change server state.
        // 点赞 / 投币 / 收藏成功：**medium**（规格 §3），一次操作只发一次。
        .sensoryFeedback(.impact(weight: .medium), trigger: coined) { _, new in new > 0 }
        .sensoryFeedback(.impact(weight: .medium), trigger: favorited) { _, new in new }
        .sensoryFeedback(.selection, trigger: model.watchLaterVideos.contains(video.bvid)) { _, saved in saved }
        .task {
            if model.hasAccount, model.favoriteFolders.isEmpty {
                await model.loadPlaylists()
            }
        }
    }

    // MARK: - Like (tap) / Triple (long press)

    private var liked: Bool { model.relation?.like == true }

    private var likeButton: some View {
        ActionCell(
            glyph: .symbol(liked ? "hand.thumbsup.fill" : "hand.thumbsup"),
            label: liked ? "已点赞" : "点赞",
            caption: "点赞",
            isActive: liked,
            progress: isTriplePressing ? 1 : 0
        )
        .scaleEffect(isPressingLike ? 0.94 : 1)
        .animation(.easeOut(duration: 0.12), value: isPressingLike)
        .contentShape(Rectangle())
        .onTapGesture {
            Task { await model.toggleLike() }
        }
        .onLongPressGesture(minimumDuration: 0.6, maximumDistance: 24) {
            isTriplePressing = false
            tripleTick += 1
            Task { await model.tripleVideo() }
        } onPressingChanged: { pressing in
            if isPressingLike != pressing { isPressingLike = pressing }
            withAnimation(pressing ? .linear(duration: 0.6) : .spring(duration: 0.25)) {
                isTriplePressing = pressing
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: liked) { _, new in new }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("长按一键三连")
    }

    // MARK: - Coin

    private var coined: Int { model.relation?.coin ?? 0 }

    private var coinMenu: some View {
        Menu {
            Button("投 1 枚") { Task { await model.addCoin(multiply: 1) } }
            Button("投 2 枚") { Task { await model.addCoin(multiply: 2) } }
                .disabled(coined >= 2)
        } label: {
            ActionCell(
                glyph: .coin,
                label: "投币",
                caption: "投币",
                isActive: coined > 0
            )
        }
        .disabled(coined >= 2)
        .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
    }

    // MARK: - Favorite

    private var favorited: Bool { model.relation?.favorite == true }

    private var favoriteMenu: some View {
        Menu {
            if !model.hasAccount {
                Button("登录后收藏") { model.presentLogin(reason: LoginCopy.syncFavoritesAndHistory) }
            } else if model.favoriteFolders.isEmpty {
                Button("加载收藏夹…") { Task { await model.loadPlaylists(force: true) } }
            } else {
                Section("收藏到") {
                    ForEach(model.favoriteFolders) { folder in
                        Button(folder.title) {
                            Task { await model.addToFavorite(folderID: folder.id) }
                        }
                    }
                }
            }
        } label: {
            ActionCell(
                glyph: .symbol(favorited ? "star.fill" : "star"),
                label: "收藏",
                caption: "收藏",
                isActive: favorited
            )
        }
        .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
    }

    // MARK: - Watch later

    private var isSaved: Bool { model.watchLaterVideos.contains(video.bvid) }

    private var watchLaterButton: some View {
        Button {
            Task { await model.addToWatchLater() }
        } label: {
            ActionCell(
                glyph: .symbol(isSaved ? "clock.fill" : "clock"),
                label: isSaved ? "已添加稍后看" : "稍后看",
                caption: "稍后再看",
                isActive: isSaved
            )
        }
        .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
    }

    // MARK: - Download

    @ViewBuilder
    private var downloadAction: some View {
        if let job = model.downloadJob(for: video) {
            Button {
                Task { await handleDownloadTap(job) }
            } label: {
                ActionCell(
                    glyph: .symbol(downloadIcon(job)),
                    label: "缓存",
                    caption: "缓存",
                    isActive: job.isCompleted
                )
            }
            .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
            .accessibilityValue(downloadLabel(job))
        } else {
            Menu {
                Section("下载清晰度") {
                    ForEach(downloadQualities, id: \.self) { qn in
                        Button(DownloadJob.qualityLabel(qn)) {
                            Task { await model.startDownload(for: video, detail: detail, qn: Int64(qn)) }
                        }
                    }
                }
            } label: {
                ActionCell(glyph: .offline, label: "缓存", caption: "缓存")
            }
            .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
        }
    }

    private func downloadLabel(_ job: DownloadJob) -> String {
        if job.isCompleted { return "已缓存" }
        if job.isPaused { return "已暂停" }
        if job.isFailed { return "重试" }
        return "\(Int(job.progress * 100))%"
    }

    private func downloadIcon(_ job: DownloadJob) -> String {
        if job.isCompleted { return "checkmark.circle.fill" }
        if job.isPaused || job.isFailed { return "arrow.clockwise.circle" }
        return "pause.circle"
    }

    private func handleDownloadTap(_ job: DownloadJob) async {
        if job.isCompleted {
            model.showToast("已缓存，可在「我的 · 下载」离线观看")
        } else if job.isDownloading {
            await model.pauseDownload(job)
        } else {
            await model.resumeDownload(job)
        }
    }

    // MARK: - Share

    @ViewBuilder
    private var shareLink: some View {
        if let onShare {
            Button(action: onShare) {
                ActionCell(glyph: .share, label: "分享", caption: "分享")
            }
            .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
        } else {
            ShareLink(item: video.pageURL) {
                ActionCell(glyph: .share, label: "分享", caption: "分享")
            }
            .buttonStyle(BtbPressableStyle(scale: 0.94, haptic: true))
        }
    }
}

private struct ActionCell: View {
    enum Glyph {
        case symbol(String)
        case coin
        case offline
        case share
    }

    let glyph: Glyph
    /// VoiceOver 文案。
    let label: String
    /// 图标下方的短文字（`meta` 12/16）：点赞 / 投币 / 收藏 / 稍后再看 / 缓存 / 分享。
    var caption: String?
    var isActive = false
    /// 0...1 ring drawn around the icon while a long-press is building up.
    var progress: CGFloat = 0

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: Apple.Metric.Grid.xs) {
            glyphView
                .overlay {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Apple.accent(scheme), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 40, height: 40)
                        .opacity(progress > 0 ? 1 : 0)
                }
                .foregroundStyle(isActive ? Apple.accent(scheme) : Apple.label2(scheme))
                .frame(width: 22, height: 22)

            // 文字 `meta` 12/16；图标与文字间距 4。
            Text(caption ?? label)
                .appleFont(Apple.Typeface.meta)
                .foregroundStyle(isActive ? Apple.accent(scheme) : Apple.label2(scheme))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: Apple.Metric.hitArea)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .animation(BtbMotion.snappy, value: isActive)
    }

    @ViewBuilder
    private var glyphView: some View {
        switch glyph {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 22, weight: .regular))
                .symbolEffect(.bounce, value: isActive)
                .contentTransition(.symbolEffect(.replace))
        case .coin:
            BiliCoinIcon()
                .frame(width: 22, height: 22)
        case .offline:
            // 文件夹本体墨迹约 0.86 × 边，29 边 → 25pt，与邻位图标等大。
            BiliOfflineIcon()
                .frame(width: 22, height: 22)
        case .share:
            BiliShareIcon()
                .frame(width: 22, height: 22)
        }
    }
}
