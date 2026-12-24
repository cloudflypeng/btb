import AVFoundation
import AVKit
import UIKit

/// 播放页（UIKit 版）：视频画布 + 控制层 + 手势 + 信息区（简介 / 评论）+ 相关推荐。
///
/// 对应的 SwiftUI 原件是 `MobilePlayerView.swift`；播放控制、清晰度、字幕、弹幕、
/// 投屏、进度全部走 `MobilePlaybackController`。
@MainActor
final class MobilePlayerViewController: UIViewController, UIScrollViewDelegate {

    let video: VideoItem
    let model: AppModel
    var onClose: (() -> Void)?

    private let playback = MobilePlaybackController()
    private let cast = MobileCastController()
    private let hudModel = MobilePlayerHUDModel()
    private let thumbnails = VideoThumbnails()
    private var wait = MobileWaitMachine()

    // 画布
    private let canvas = UIView()
    private let surface = VideoSurfaceView()
    private let coverView = RemoteImageView()
    private let gestureView = MobilePlayerGestureView()
    private var controls: PlayerControlsView!
    private let feedback = MobilePlayerFeedbackView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private var failureView: VideoFailureStateView?
    private let subtitleLabel = PlayerPaddedLabel()

    // 信息区
    private let infoScroll = UIScrollView()
    private let infoStack = UIStackView()
    private var isTitleExpanded = false
    /// 评论区锚点：用来判断底部输入栏该不该露出来。
    private weak var commentsAnchor: UIView?
    private var commentBarShown: Bool?
    private var isDescExpanded = false
    private var isFill = false
    private var pendingContentOffset: CGPoint?

    // 评论（对应 SwiftUI 的评论区 + 底部输入栏）
    private var commentText = ""
    private var replyTarget: VideoComment?
    private var expandedComments: Set<Int64> = []
    private let commentWait = MobileWaitMachine()
    private let commentWaitLoop = ObservedValueLoop()
    private var commentWaitPending: Bool?
    private var commentWaitFailed: Bool?
    private let commentBar = UIView()
    private let commentInputBar = PlayerCommentInputBar()
    private let commentLoginBar = PlayerCommentLoginBar()
    private var commentBarBottom: NSLayoutConstraint!
    private var commentBarContentBottom: NSLayoutConstraint!
    private weak var commentsFooter: InfiniteFooterView?
    private var keyboardOverlap: CGFloat = 0

    // 控制层显隐
    private var controlsVisible = true
    private var lastPlaying = false
    private var hideControlsTask: Task<Void, Never>?
    private var progressTimer: Timer?

    private var landscape: Bool { view.bounds.width > view.bounds.height }

    init(video: VideoItem, model: AppModel) {
        self.video = video
        self.model = model
        super.init(nibName: nil, bundle: nil)
        self.controls = PlayerControlsView(playback: playback)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    /// 画面顶到屏幕顶，状态栏叠在画面上 → 用浅色状态栏文字。
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildCanvas()
        buildInfo()
        wire()
        armPlayback()
        armModel()
        start()
        rebuildInfo()
        armCommentWait()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardFrameWillChange(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    deinit {
        // `ObservedValueLoop` 是 @MainActor 类：deinit 里不能直接调它的方法，
        // 交给主线程上的任务收尾（它本身是 Sendable）。
        let loop = commentWaitLoop
        Task { @MainActor in loop.stop() }
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        MobileOrientation.shared.setAllowsLandscape(true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        MobileOrientation.shared.setAllowsLandscape(false)
        hideControlsTask?.cancel()
        progressTimer?.invalidate()
        // 电视流是经这台手机转发的：离开播放页就结束投屏会话。
        if cast.hasTarget {
            let target = cast
            let controller = playback
            Task { @MainActor in
                await target.stop(playback: controller)
            }
        }
    }

    override var prefersStatusBarHidden: Bool { landscape }
    override var prefersHomeIndicatorAutoHidden: Bool { landscape }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { MobileOrientation.shared.mask }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layout()
        // 重建信息区后把滚动位置放回去（评论点赞 / 加载更多不会跳回顶部）。
        if let offset = pendingContentOffset {
            pendingContentOffset = nil
            let maxY = max(0, infoScroll.contentSize.height - infoScroll.bounds.height)
            infoScroll.contentOffset = CGPoint(x: 0, y: min(offset.y, maxY))
        }
        triggerCommentsLoadMore()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.layout()
            self?.setNeedsStatusBarAppearanceUpdate()
        })
    }

    private func layout() {
        let bounds = view.bounds
        let isLandscape = bounds.width > bounds.height
        if isLandscape {
            canvas.frame = bounds
            infoScroll.isHidden = true
            commentBar.isHidden = true
        } else {
            // 画面顶到屏幕顶（状态栏叠在画面上），不留白带。
            let top = view.safeAreaInsets.top
            let canvasHeight = (bounds.width * 9 / 16).rounded()
            canvas.frame = CGRect(x: 0, y: 0, width: bounds.width, height: canvasHeight)
            controls.topSafeInset = top
            infoScroll.isHidden = false
            // 底部评论条（输入栏 / 登录提示）占掉的高度 + 键盘高度。
            let barHeight = commentBar.isHidden ? 0 : commentBar.bounds.height
            infoScroll.frame = CGRect(
                x: 0,
                y: canvasHeight,
                width: bounds.width,
                height: max(bounds.height - canvasHeight - barHeight - keyboardOverlap, 0)
            )
        }
        gestureView.allowsDismissDrag = !isLandscape
        gestureView.allowsEdgeDismiss = isLandscape
        controls.isFullscreen = isLandscape
        updateCommentBarBottomInset()
    }

    // MARK: - 画布

    private func buildCanvas() {
        canvas.backgroundColor = .black
        canvas.clipsToBounds = true
        view.addSubview(canvas)

        surface.translatesAutoresizingMaskIntoConstraints = false
        surface.onLayerReady = { [weak self] layer in self?.playback.attach(playerLayer: layer) }
        surface.onLayerReadyForDisplay = { [weak self] in self?.playback.markSurfaceReady() }
        canvas.addSubview(surface)

        coverView.translatesAutoresizingMaskIntoConstraints = false
        coverView.placeholderIcon = nil
        coverView.clipsToBounds = true
        canvas.addSubview(coverView)

        gestureView.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(gestureView)

        controls.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(controls)

        feedback.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(feedback)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = .systemFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .white
        subtitleLabel.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        subtitleLabel.layer.cornerRadius = 6
        subtitleLabel.layer.cornerCurve = .continuous
        subtitleLabel.clipsToBounds = true
        subtitleLabel.numberOfLines = 0
        subtitleLabel.textAlignment = .center
        subtitleLabel.isHidden = true
        canvas.addSubview(subtitleLabel)

        spinner.color = .white
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        canvas.addSubview(spinner)

        let canvasLayers: [UIView] = [surface, coverView, gestureView, controls, feedback]
        for sub in canvasLayers {
            NSLayoutConstraint.activate([
                sub.topAnchor.constraint(equalTo: canvas.topAnchor),
                sub.leadingAnchor.constraint(equalTo: canvas.leadingAnchor),
                sub.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
                sub.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
            ])
        }
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
            subtitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: canvas.leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: canvas.trailingAnchor, constant: -24),
            subtitleLabel.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            subtitleLabel.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: -78),
        ])
    }

    // MARK: - 信息区

    private func buildInfo() {
        infoScroll.translatesAutoresizingMaskIntoConstraints = false
        infoScroll.backgroundColor = AppleUI.bg
        infoScroll.alwaysBounceVertical = true
        infoScroll.delegate = self
        infoScroll.keyboardDismissMode = .interactive
        // 相关推荐是横滑货架：外层滚动时不取消落在内层的触摸。
        infoScroll.canCancelContentTouches = false
        view.addSubview(infoScroll)

        infoStack.axis = .vertical
        infoStack.alignment = .fill
        infoStack.spacing = 0
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoScroll.addSubview(infoStack)
        NSLayoutConstraint.activate([
            infoStack.topAnchor.constraint(equalTo: infoScroll.contentLayoutGuide.topAnchor),
            infoStack.leadingAnchor.constraint(equalTo: infoScroll.contentLayoutGuide.leadingAnchor),
            infoStack.trailingAnchor.constraint(equalTo: infoScroll.contentLayoutGuide.trailingAnchor),
            infoStack.bottomAnchor.constraint(equalTo: infoScroll.contentLayoutGuide.bottomAnchor),
            infoStack.widthAnchor.constraint(equalTo: view.widthAnchor),
        ])

        buildCommentBar()
    }

    /// 底部评论条（只在评论 tab 出现）：登录后是输入栏，未登录是「登录 / 查看更多评论」。
    private func buildCommentBar() {
        commentBar.translatesAutoresizingMaskIntoConstraints = false
        commentBar.backgroundColor = AppleUI.bg
        commentBar.isHidden = true
        view.addSubview(commentBar)

        let sep = UIView()
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.backgroundColor = AppleUI.sep
        commentBar.addSubview(sep)

        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 0
        content.translatesAutoresizingMaskIntoConstraints = false
        content.addArrangedSubview(commentInputBar)
        content.addArrangedSubview(commentLoginBar)
        commentBar.addSubview(content)

        commentBarBottom = commentBar.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        commentBarContentBottom = content.bottomAnchor.constraint(equalTo: commentBar.bottomAnchor)

        NSLayoutConstraint.activate([
            commentBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            commentBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sep.topAnchor.constraint(equalTo: commentBar.topAnchor),
            sep.leadingAnchor.constraint(equalTo: commentBar.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: commentBar.trailingAnchor),
            sep.heightAnchor.constraint(equalToConstant: 0.5),
            content.topAnchor.constraint(equalTo: sep.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: commentBar.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: commentBar.trailingAnchor),
            commentBarContentBottom,
            commentBarBottom,
        ])

        commentInputBar.onTextChange = { [weak self] text in
            self?.commentText = text
        }
        commentInputBar.onSend = { [weak self] in self?.sendComment() }
        commentInputBar.onCancelReply = { [weak self] in
            self?.replyTarget = nil
            self?.applyCommentBar()
        }
        commentLoginBar.onTap = { [weak self] in self?.model.presentLogin() }

        refreshCommentBarContent()
    }

    /// 输入栏 / 登录提示条二选一（内容区用 stack 里的隐藏自动收起）。
    private func refreshCommentBarContent() {
        let loggedIn = model.hasAccount
        commentInputBar.isHidden = !loggedIn
        commentLoginBar.isHidden = loggedIn
        layout()
    }

    /// 底部评论条只在「评论区快露出来」时出现（详情页是一整页，不是 tab）。
    private func updateCommentBarVisibility() {
        guard let anchor = commentsAnchor, infoScroll.bounds.height > 0 else {
            if commentBarShown != false {
                commentBarShown = false
                commentBar.isHidden = true
                layout()
            }
            return
        }
        let rect = anchor.convert(anchor.bounds, to: infoScroll)
        let threshold = infoScroll.contentOffset.y + infoScroll.bounds.height - 80
        let shouldShow = rect.minY < threshold
        guard shouldShow != commentBarShown else { return }
        commentBarShown = shouldShow
        commentBar.isHidden = !shouldShow
        layout()
    }

    /// 刷新输入栏（占位文案 / 回复目标 / 发送状态 / 头像）。
    private func applyCommentBar() {
        refreshCommentBarContent()
        commentInputBar.update(
            text: commentText,
            replyTarget: replyTarget,
            isPosting: model.isPostingComment,
            avatarURL: model.activeAccount?.avatarURL
        )
    }

    /// 详情页是一整页：标题 / 数据行 / UP 行 / 简介 / 操作行 / 相关推荐 / 评论（不再分 tab）。
    private func rebuildInfo() {
        let offset = infoScroll.contentOffset
        infoStack.arrangedSubviews.forEach {
            infoStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        infoStack.addArrangedSubview(makeDetailSection())
        infoStack.addArrangedSubview(PlayerDetailSeparator())
        infoStack.addArrangedSubview(makeRelatedSection())
        infoStack.addArrangedSubview(PlayerDetailSeparator())
        infoStack.addArrangedSubview(makeCommentsSection())
        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 28).isActive = true
        infoStack.addArrangedSubview(spacer)
        pendingContentOffset = offset
        updateCommentBarVisibility()
    }

    @objc private func toggleDanmaku() {
        playback.danmakuEnabled.toggle()
        MobileHaptics.light()
    }

    private var detail: VideoInfoData? {
        model.detailBVID == video.bvid ? model.detail : nil
    }

    // MARK: - 详情页（标题 / 数据行 / UP 行 / 简介 / 操作行）

    /// 详情页上半部分。
    private func makeDetailSection() -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .fill
        container.spacing = 0

        // 等待 / 失败
        if wait.phase == .failed {
            let box = UIView()
            box.heightAnchor.constraint(equalToConstant: detail == nil ? 120 : 44).isActive = true
            let state: UIView = detail == nil
                ? FailureStateView(onRetry: { [weak self] in self?.retryDetail() })
                : FailureBannerView(onRetry: { [weak self] in self?.retryDetail() })
            box.addFilling(state)
            container.addArrangedSubview(box)
        }

        // 标题（20 Bold，最多 3 行）
        let title = PlayerDetailTitleView(
            title: detail?.title ?? video.title,
            expanded: isTitleExpanded
        )
        title.onToggleExpand = { [weak self] in
            guard let self else { return }
            self.isTitleExpanded.toggle()
            self.rebuildInfo()
        }
        container.addArrangedSubview(padded(title, top: 12, bottom: 8))

        // 数据行（UP 名 · 播放 · 弹幕 · 日期）
        container.addArrangedSubview(padded(makeStatsRow(), top: 0, bottom: 14))

        // UP 行（头像 36 + 昵称 + 关注胶囊）
        container.addArrangedSubview(padded(makeOwnerRow(), top: 0, bottom: 14))

        // 简介（15 次文字色，最多 2 行 + 展开）
        if let desc = makeDescSection() {
            container.addArrangedSubview(padded(desc, top: 0, bottom: 18))
        }

        // 操作行（喜欢 / 投币 / 收藏 / 分享）+ 次级功能行
        container.addArrangedSubview(padded(makeActionBar(), top: 0, bottom: 18))

        return container
    }

    /// 左右留白 20 的容器。
    private func padded(_ content: UIView, top: CGFloat, bottom: CGFloat) -> UIView {
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            content.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            content.topAnchor.constraint(equalTo: wrap.topAnchor, constant: top),
            content.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -bottom),
        ])
        return wrap
    }

    /// 数据行：「UP 名 · 223.7万播放 · 7607 弹幕 · 昨天」（数字等宽）。
    private func makeStatsRow() -> UIView {
        let upName = detail?.owner?.name ?? (video.ownerName.isEmpty ? "UP主" : video.ownerName)
        let views = detail?.stat?.view ?? video.viewCount
        let danmaku = detail?.stat?.danmaku ?? video.danmakuCount
        let dateText = PlayerDetailCopy.relativeDay(detail?.publishedAt ?? video.publishedAt)
        return PlayerDetailStatsRow(
            upName: upName,
            viewCount: views,
            danmakuCount: danmaku,
            dateText: dateText
        )
    }

    /// UP 行：头像 36 + 昵称 15 + 右侧「关注」胶囊。
    private func makeOwnerRow() -> UIView {
        let avatarURL = MediaURL.normalize(detail?.owner?.face) ?? video.ownerFaceURL
        let name = detail?.owner?.name ?? video.ownerName
        let followed = model.relation?.attention == true
        let row = PlayerDetailOwnerRow(avatarURL: avatarURL, name: name, followed: followed)
        row.onToggleFollow = { [weak self] in
            guard let self else { return }
            if self.model.hasAccount {
                Task { await self.model.toggleFollow() }
            } else {
                self.model.presentLogin(reason: LoginCopy.followUP)
            }
        }
        return row
    }

    /// 简介：15 次文字色，最多 2 行 + 「展开」。
    private func makeDescSection() -> UIView? {
        let text = (detail?.desc ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let view = PlayerDetailDescView(
            text: text,
            expanded: isDescExpanded,
            showsToggle: text.count > 40
        )
        view.onToggleExpand = { [weak self] in
            guard let self else { return }
            self.isDescExpanded.toggle()
            self.rebuildInfo()
        }
        return view
    }

    /// 操作行：喜欢 / 投币 / 收藏 / 分享（44 圆形次级面 + 18 图标 + 12 标签）。
    private func makeActionBar() -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .fill
        container.spacing = 16

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.distribution = .fillEqually
        row.spacing = 0

        let liked = model.relation?.like == true
        let likeButton = PlayerDetailActionButton(
            glyph: .symbol(liked ? "hand.thumbsup.fill" : "hand.thumbsup"),
            caption: "喜欢",
            active: liked
        ) { [weak self] in
            guard let self else { return }
            if self.model.hasAccount {
                Task { await self.model.toggleLike() }
            } else {
                self.model.presentLogin()
            }
        }
        row.addArrangedSubview(likeButton)

        let coined = model.relation?.coin ?? 0
        let coinButton = PlayerDetailActionButton(glyph: .coin, caption: "投币", active: coined > 0)
        coinButton.showsMenuAsPrimaryAction = true
        coinButton.menu = UIMenu(children: [
            UIAction(title: "投 1 枚") { [weak self] _ in
                Task { await self?.model.addCoin(multiply: 1) }
            },
            UIAction(title: "投 2 枚", attributes: coined >= 2 ? .disabled : []) { [weak self] _ in
                Task { await self?.model.addCoin(multiply: 2) }
            },
        ])
        row.addArrangedSubview(coinButton)

        let favorited = model.relation?.favorite == true
        let favoriteButton = PlayerDetailActionButton(
            glyph: .symbol(favorited ? "star.fill" : "star"),
            caption: "收藏",
            active: favorited
        )
        favoriteButton.showsMenuAsPrimaryAction = true
        favoriteButton.menu = makeFavoriteMenu()
        row.addArrangedSubview(favoriteButton)

        let shareButton = PlayerDetailActionButton(glyph: .share, caption: "分享", active: false) { [weak self] in
            self?.openShare()
        }
        row.addArrangedSubview(shareButton)

        container.addArrangedSubview(row)
        container.addArrangedSubview(makeSecondaryActions())
        return container
    }

    /// 次级功能行：稍后再看 / 缓存 / 投屏（功能保留，不挤主操作行）。
    private func makeSecondaryActions() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 20

        let saved = model.watchLaterVideos.contains(video.bvid)
        let later = PlayerDetailSecondaryButton(
            title: saved ? "已添加稍后看" : "稍后再看",
            systemImage: saved ? "clock.fill" : "clock"
        ) { [weak self] in
            Task { await self?.model.addToWatchLater() }
        }
        row.addArrangedSubview(later)

        if let job = model.downloadJob(for: video) {
            let symbol: String
            if job.isCompleted { symbol = "checkmark.circle.fill" }
            else if job.isPaused || job.isFailed { symbol = "arrow.clockwise.circle" }
            else { symbol = "pause.circle" }
            let title: String
            if job.isCompleted { title = "已缓存" }
            else if job.isPaused { title = "缓存已暂停" }
            else if job.isFailed { title = "缓存失败" }
            else { title = "缓存中" }
            let button = PlayerDetailSecondaryButton(title: title, systemImage: symbol) { [weak self] in
                guard let self else { return }
                Task { await self.handleDownloadTap(job) }
            }
            row.addArrangedSubview(button)
        } else {
            let button = PlayerDetailSecondaryButton(title: "缓存", systemImage: "arrow.down.circle")
            button.showsMenuAsPrimaryAction = true
            let qualities: [Int64] = [127, 126, 125, 120, 116, 112, 80, 74, 64, 32, 16]
            let actions = qualities.map { qn in
                UIAction(title: DownloadJob.qualityLabel(Int(qn))) { [weak self] _ in
                    guard let self else { return }
                    Task { await self.model.startDownload(for: self.video, detail: self.detail, qn: qn) }
                }
            }
            button.menu = UIMenu(title: "下载清晰度", children: actions)
            row.addArrangedSubview(button)
        }

        let cast = PlayerDetailSecondaryButton(title: "投屏", systemImage: "tv.and.mediabox") { [weak self] in
            self?.openSystemCast()
        }
        row.addArrangedSubview(cast)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(spacer)
        return row
    }

    private func makeFavoriteMenu() -> UIMenu {
        if !model.hasAccount {
            return UIMenu(children: [
                UIAction(title: "登录后收藏") { [weak self] _ in
                    self?.model.presentLogin(reason: LoginCopy.syncFavoritesAndHistory)
                },
            ])
        }
        if model.favoriteFolders.isEmpty {
            return UIMenu(children: [
                UIAction(title: "加载收藏夹…") { [weak self] _ in
                    Task { await self?.model.loadPlaylists(force: true) }
                },
            ])
        }
        let folders = model.favoriteFolders.map { folder in
            UIAction(title: folder.title) { [weak self] _ in
                Task { await self?.model.addToFavorite(folderID: folder.id) }
            }
        }
        return UIMenu(title: "收藏到", children: folders)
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

    /// 相关推荐：横向货架（与首页同一套卡面），分区标题右侧「查看全部 ›」。
    private func makeRelatedSection() -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .fill
        container.spacing = 0

        let header = ShelfSectionHeaderView(title: "相关推荐")
        header.onOpenAll = { [weak self] in self?.openRelatedAll() }
        container.addArrangedSubview(padded(header, top: 14, bottom: 6))

        if model.relatedVideos.isEmpty {
            let empty = UILabel(
                text: "暂无相关推荐",
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: AppleUI.Role.textTertiary,
                alignment: .center
            )
            empty.heightAnchor.constraint(equalToConstant: 64).isActive = true
            container.addArrangedSubview(empty)
        } else {
            let shelf = ShelfCollectionView()
            let entries = model.relatedVideos.prefix(12).map { MobileHomeEntry(video: $0) }
            shelf.configure(entries: entries, style: .standard, showsLoginPrompt: false)
            shelf.onSelect = { [weak self] entry in self?.playRelated(entry.video) }
            shelf.heightAnchor.constraint(equalToConstant: ShelfStyle.standard.cardHeight).isActive = true
            container.addArrangedSubview(shelf)
        }

        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 16).isActive = true
        container.addArrangedSubview(spacer)
        return container
    }

    /// 「查看全部 ›」：打开相关推荐的完整列表。
    private func openRelatedAll() {
        let list = MobilePlayerRelatedListViewController(
            videos: Array(model.relatedVideos),
            onSelect: { [weak self] video in self?.playRelated(video) }
        )
        list.modalPresentationStyle = .pageSheet
        if let sheet = list.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
        }
        present(list, animated: true)
    }

    private func playRelated(_ related: VideoItem) {
        guard related.bvid != video.bvid else { return }
        playback.stop()
        let next = MobilePlayerViewController(video: related, model: model)
        next.onClose = onClose
        next.modalPresentationStyle = .fullScreen
        present(next, animated: false)
    }

    // MARK: 评论

    /// 评论区：头（标题 + 排序）+ 体（骨架 / 空态 / 失败态 / 列表 + 页脚）。
    private func makeCommentsSection() -> UIView {
        syncCommentWait()
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .fill
        container.spacing = 0
        container.isLayoutMarginsRelativeArrangement = true
        container.layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)

        // 锚点：用来判断底部输入栏该不该出现。
        let anchor = UIView()
        anchor.translatesAutoresizingMaskIntoConstraints = false
        anchor.heightAnchor.constraint(equalToConstant: 1).isActive = true
        container.addArrangedSubview(anchor)
        commentsAnchor = anchor

        let header = PlayerCommentsHeaderView(total: model.commentTotal, sort: model.commentSort) { [weak self] sort in
            guard let self else { return }
            Task { await self.model.setCommentSort(sort) }
        }
        header.onOpenAll = { [weak self] in self?.openAllComments() }
        container.addArrangedSubview(padded(header, top: 16, bottom: 0))
        // 正文与头之间留 8（SwiftUI：commentsBody.padding(.top, 8)）
        container.setCustomSpacing(8, after: header)

        switch commentWait.phase {
        case .failed:
            if model.comments.isEmpty {
                let box = UIView()
                box.heightAnchor.constraint(equalToConstant: 96).isActive = true
                box.addFilling(FailureStateView(onRetry: { [weak self] in self?.retryComments() }))
                container.addArrangedSubview(box)
            } else {
                // 已经有旧评论：失败只是一条轻提示，不清空列表。
                container.addArrangedSubview(FailureBannerView(onRetry: { [weak self] in self?.retryComments() }))
                container.addArrangedSubview(makeCommentsList())
                container.addArrangedSubview(makeCommentsFooter())
            }
        case .skeleton:
            container.addArrangedSubview(padded(PlayerCommentSkeletonView(), top: 0, bottom: 0))
        case .waiting:
            let box = UIView()
            box.heightAnchor.constraint(equalToConstant: 40).isActive = true
            container.addArrangedSubview(box)
        case .idle:
            if model.comments.isEmpty {
                container.addArrangedSubview(padded(
                    PlayerCommentEmptyView(onAction: { [weak self] in self?.commentEmptyAction() }),
                    top: 0,
                    bottom: 0
                ))
            } else {
                container.addArrangedSubview(padded(makeCommentsList(), top: 0, bottom: 0))
                container.addArrangedSubview(makeCommentsFooter())
            }
        }
        return container
    }

    /// 「全部 N ›」：打开独立评论页（大标题「评论」+ 返回 + 分段排序 + 底部输入条）。
    private func openAllComments() {
        guard presentedViewController == nil else { return }
        let page = MobileCommentListViewController(video: video, model: model)
        let nav = UINavigationController(rootViewController: page)
        nav.navigationBar.prefersLargeTitles = true
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }

    private func makeCommentsList() -> UIView {
        let list = UIStackView()
        list.axis = .vertical
        list.alignment = .fill
        list.spacing = 12
        for comment in model.comments {
            list.addArrangedSubview(makeCommentRow(comment))
        }
        return list
    }

    /// 无限滚动页脚：加载中转圈 / 重试 / 没有更多评论了。
    private func makeCommentsFooter() -> UIView {
        let footer = InfiniteFooterView(onLoadMore: { [weak self] in
            guard let self else { return }
            Task { await self.model.loadMoreComments() }
        })
        footer.update(
            isLoading: model.isLoadingComments,
            hasMore: model.comments.count < model.commentTotal,
            failed: model.commentsError != nil,
            endText: PlayerCopy.commentNoMore
        )
        commentsFooter = footer
        return footer
    }

    private func makeCommentRow(_ comment: VideoComment) -> UIView {
        let row = PlayerCommentRowView(
            comment: comment,
            isEnabled: model.hasAccount,
            isExpanded: expandedComments.contains(comment.id)
        )
        row.onToggleExpand = { [weak self] in
            guard let self else { return }
            if self.expandedComments.contains(comment.id) {
                self.expandedComments.remove(comment.id)
            } else {
                self.expandedComments.insert(comment.id)
            }
            self.rebuildInfo()
        }
        row.onLike = { [weak self] in
            guard let self else { return }
            Task { await self.model.toggleCommentLike(comment) }
        }
        row.onReply = { [weak self] in self?.beginReply(to: comment) }
        row.onCopy = { UIPasteboard.general.string = comment.message }
        row.onReport = { [weak self] reason in
            guard let self else { return }
            Task { await self.model.reportComment(comment, reason: reason) }
        }
        row.onCompose = { [weak self] in self?.commentEmptyAction() }
        row.onRequestReport = { [weak self] in
            guard let self else { return }
            self.presentCommentReportReasons { reason in
                Task { await self.model.reportComment(comment, reason: reason) }
            }
        }
        return row
    }

    /// 「重试」：立刻回到骨架态（请求状态机自己管超时），再发一次。
    private func retryComments() {
        commentWait.retry()
        Task { await model.reloadComments() }
    }

    /// 空态的「来发第一条评论」：已登录聚焦输入框，未登录拉登录。
    private func commentEmptyAction() {
        if model.hasAccount {
            commentInputBar.focusInput()
        } else {
            model.presentLogin()
        }
    }

    /// 点「回复」：没有线程页，就把这条根评论设为回复目标并聚焦输入框。
    private func beginReply(to comment: VideoComment) {
        guard model.hasAccount else {
            model.presentLogin()
            return
        }
        replyTarget = comment
        applyCommentBar()
        commentInputBar.focusInput()
    }

    private func sendComment() {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sent = await self.model.postComment(text, replyTo: self.replyTarget)
            if sent {
                self.commentText = ""
                self.replyTarget = nil
                self.commentInputBar.setText("")
                self.applyCommentBar()
                self.commentInputBar.dismissKeyboard()
            }
        }
    }

    /// 把请求状态接到等待状态机（骨架 400ms 后出现，超时切失败态）。
    private func syncCommentWait() {
        let pending = model.isLoadingComments && model.comments.isEmpty
        let failed = model.commentsError != nil
        guard pending != commentWaitPending || failed != commentWaitFailed else { return }
        commentWaitPending = pending
        commentWaitFailed = failed
        commentWait.update(pending: pending, failed: failed)
    }

    /// 观察等待状态机的阶段变化（骨架 ↔ 失败态是延时发生的，不会经过模型）。
    private func armCommentWait() {
        commentWaitLoop.run(
            read: { [weak self] in _ = self?.commentWait.phase },
            onChange: { [weak self] in
                guard let self else { return }
                self.rebuildInfo()
            }
        )
    }

    /// 滚到接近底部时加载下一页（对应 SwiftUI 的 InfiniteScrollFooter.onAppear）。
    private func triggerCommentsLoadMore() {
        guard let footer = commentsFooter else { return }
        let distance = infoScroll.contentSize.height - (infoScroll.contentOffset.y + infoScroll.bounds.height)
        if distance < 240 {
            footer.triggerIfNeeded()
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === infoScroll else { return }
        updateCommentBarVisibility()
        triggerCommentsLoadMore()
    }

    // MARK: 键盘

    @objc private func keyboardFrameWillChange(_ note: Notification) {
        guard let frameValue = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else { return }
        let frame = view.convert(frameValue.cgRectValue, from: nil)
        let overlap = max(0, view.bounds.maxY - frame.minY)
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        let curve = (note.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int) ?? 7
        applyKeyboardOverlap(overlap, duration: duration, curve: curve)
    }

    @objc private func keyboardWillHide(_ note: Notification) {
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        let curve = (note.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int) ?? 7
        applyKeyboardOverlap(0, duration: duration, curve: curve)
    }

    private func applyKeyboardOverlap(_ overlap: CGFloat, duration: Double, curve: Int) {
        keyboardOverlap = overlap
        commentBarBottom.constant = -overlap
        updateCommentBarBottomInset()
        let options = UIView.AnimationOptions(rawValue: UInt(curve << 16))
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.view.layoutIfNeeded()
            self.layout()
        }
    }

    /// 键盘收起时，输入栏内容要抬到 Home 指示条上方（SwiftUI 的 safeAreaInset 效果）。
    private func updateCommentBarBottomInset() {
        let inset = keyboardOverlap > 0 ? 0 : view.safeAreaInsets.bottom
        if commentBarContentBottom.constant != -inset {
            commentBarContentBottom.constant = -inset
        }
    }

    // MARK: - 事件接线

    private func wire() {
        controls.onDismiss = { [weak self] in self?.close() }
        controls.onToggleFullscreen = { [weak self] in
            guard let self else { return }
            self.requestOrientation(self.landscape ? .portrait : .landscapeRight)
        }
        controls.onOpenShareSheet = { [weak self] in self?.openSettingsSheet() }
        controls.onCast = { [weak self] in self?.openCastSheet() }
        controls.onMore = { [weak self] in self?.presentMoreSheet() }
        controls.onRoutePickerTouch = { [weak self] in
            // 投屏前先暂停播放（弹层不盖住画面）。
            self?.playback.pause()
        }

        controls.scrubber.onScrubBegan = { [weak self] in
            guard let self else { return }
            self.playback.isScrubbing = true
            self.hideControlsTask?.cancel()
        }
        controls.scrubber.onScrubChanged = { [weak self] in
            guard let self else { return }
            self.playback.scrubTime = self.controls.scrubber.currentScrubTime
            self.controls.refreshDuringScrub()
        }
        controls.scrubber.onScrubEnded = { [weak self] in
            guard let self else { return }
            self.playback.finishScrub()
            self.scheduleControlsHide()
        }
        controls.scrubber.onStep = { [weak self] delta in
            self?.playback.seekBy(delta)
        }

        gestureView.playback = playback
        gestureView.hudModel = hudModel
        gestureView.controlsVisible = controlsVisible
        gestureView.onSingleTap = { [weak self] in self?.handleSingleTap() }
        gestureView.onDoubleTap = { [weak self] zone in self?.handleDoubleTap(zone) }
        gestureView.onDismissPull = { [weak self] pull in self?.handleDismissPull(pull) }
        gestureView.onDismissResult = { [weak self] committed in self?.handleDismissResult(committed) }
        // 左缘 20pt 带内拖动 → 返回上一级（与返回按钮同一条路径）。
        gestureView.onEdgeBack = { [weak self] in self?.handleEdgeBack() }
        gestureView.onPinch = { [weak self] magnification in self?.handlePinch(magnification) }

        hudModel.onChange = { [weak self] in
            guard let self else { return }
            self.feedback.apply(hud: self.hudModel.hud, zoom: self.hudModel.zoomLabel)
            let brightness = self.hudModel.videoBrightness
            self.surface.alpha = CGFloat(min(max(brightness, 0), 1))
        }
    }

    // MARK: - 数据加载

    private func start() {
        coverView.setImage(url: video.coverURL)
        cast.attach(core: model.core)
        playback.onStopCast = { [weak self] in
            guard let self else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.cast.stop(playback: self.playback)
            }
        }
        Task { @MainActor in
            model.openVideo(video)
            await playback.load(video: video, model: model)
            await model.loadDownloads()
            await model.loadWatchPage(for: video, force: true)
        }
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        controls.refresh()
        if let subtitle = playback.currentSubtitleText, !subtitle.isEmpty {
            subtitleLabel.text = subtitle
            subtitleLabel.isHidden = false
        } else {
            subtitleLabel.isHidden = true
        }
    }

    private func retryDetail() {
        wait.retry()
        Task { await model.loadWatchPage(for: video, force: true) }
    }

    private func retryVideo() {
        wait.retry()
        Task { await playback.retry() }
    }

    // MARK: - 模型 / 播放状态观察

    private func armPlayback() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.playback.isReady
            _ = self.playback.isLoading
            _ = self.playback.errorMessage
            _ = self.playback.isPlaying
            _ = self.playback.duration
            _ = self.playback.playbackRate
            _ = self.playback.selectedQuality
            _ = self.playback.qualities.count
            _ = self.playback.pictureBrightness
            _ = self.playback.isScrubbing
            _ = self.playback.danmakuEnabled
            _ = self.playback.isPiPActive
            _ = self.playback.player
        }, onChange: { [weak self] in
            self?.armPlayback()
            self?.applyPlayback()
        })
    }

    private func applyPlayback() {
        // 画面
        if let player = playback.player {
            if surface.player !== player {
                surface.player = player
            }
        }
        surface.isFill = isFill
        surface.alpha = CGFloat(min(max(hudModel.videoBrightness, 0), 1))
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.coverView.alpha = self.playback.isReady ? 0 : 1
        }
        coverView.isHidden = playback.isReady

        // 等待 / 失败
        wait.update(pending: playback.isLoading, failed: playback.errorMessage != nil)
        let phase = wait.phase
        if phase == .skeleton || (playback.isLoading && !playback.isReady) {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
        if phase == .failed || playback.errorMessage != nil {
            if failureView == nil {
                let failure = VideoFailureStateView(onRetry: { [weak self] in self?.retryVideo() })
                canvas.addSubview(failure)
                NSLayoutConstraint.activate([
                    failure.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
                    failure.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
                ])
                failureView = failure
            }
            failureView?.isHidden = false
        } else {
            failureView?.isHidden = true
        }

        controls.pictureBrightness = playback.pictureBrightness
        controls.refresh()
        controls.refreshMenu()

        // 只在播放状态真正切换时安排自动隐藏：画面亮度采样（每秒）也会触发 applyPlayback，
        // 不能因此把已隐藏的控制层再弹出来（否则 1.6 秒自动隐藏会被打断）。
        let playingNow = playback.isReady && playback.isPlaying
        if playingNow != lastPlaying {
            lastPlaying = playingNow
            if playingNow {
                scheduleControlsHideIfNeeded()
            }
        }
        if !playback.isPlaying {
            hideControlsTask?.cancel()
            hideControlsTask = nil
            setControlsVisible(true)
        }
    }

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.detailBVID
            _ = self.model.detail?.title
            _ = self.model.detail?.desc
            _ = self.model.isLoadingDetail
            _ = self.model.detailError
            _ = self.model.comments.count
            _ = self.model.commentTotal
            _ = self.model.commentsError
            _ = self.model.isLoadingComments
            _ = self.model.commentSort
            _ = self.model.isPostingComment
            _ = self.model.hasAccount
            _ = self.model.activeAccount?.avatarURL
            _ = self.model.relatedVideos.count
            _ = self.model.relation?.like
            _ = self.model.relation?.attention
            _ = self.model.activeUP?.follower
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        wait.update(pending: model.isLoadingDetail, failed: model.detailError != nil)
        rebuildInfo()
        applyCommentBar()
    }

    // MARK: - 控制层显隐

    private func setControlsVisible(_ visible: Bool) {
        guard controlsVisible != visible || controls.alpha == 0 else { return }
        controlsVisible = visible
        gestureView.controlsVisible = visible
        let animations = {
            self.controls.alpha = visible ? 1 : 0
        }
        if UIAccessibility.isReduceMotionEnabled {
            animations()
        } else {
            UIView.animate(withDuration: visible ? 0.20 : 0.25, delay: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState,
                                     visible ? .curveEaseOut : .curveEaseIn],
                           animations: animations)
        }
        controls.isUserInteractionEnabled = visible
        if visible { controls.refresh() }
    }

    private func handleSingleTap() {
        guard playback.isReady else { return }
        let next = !controlsVisible
        setControlsVisible(next)
        if next {
            scheduleControlsHide()
        } else {
            hideControlsTask?.cancel()
            hideControlsTask = nil
        }
    }

    private func handleDoubleTap(_ zone: MobilePlayerDoubleTapZone) {
        guard playback.isReady else { return }
        switch zone {
        case .rewind: playback.seekBy(-10)
        case .forward: playback.seekBy(10)
        case .toggle: playback.togglePlayback()
        }
        scheduleControlsHideIfNeeded()
    }

    private func handlePinch(_ magnification: CGFloat) {
        guard playback.isReady else { return }
        let shouldFill = magnification > 1.05 ? true : (magnification < 0.95 ? false : !isFill)
        isFill = shouldFill
        surface.isFill = shouldFill
        hudModel.showZoom(shouldFill ? "填充屏幕" : "适应屏幕")
        MobileHaptics.selection()
    }

    private func handleDismissPull(_ pull: CGFloat) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        view.transform = CGAffineTransform(translationX: 0, y: pull)
    }

    private func handleDismissResult(_ committed: Bool) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            if committed { close() }
            return
        }
        if committed {
            UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0) {
                self.view.transform = CGAffineTransform(translationX: 0, y: 1000)
            } completion: { _ in self.close() }
        } else {
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0) {
                self.view.transform = .identity
            }
        }
    }

    private func scheduleControlsHideIfNeeded() {
        if playback.isPlaying, !playback.isScrubbing, !playback.isPiPActive {
            setControlsVisible(true)
            scheduleControlsHide()
        }
    }

    private func scheduleControlsHide() {
        hideControlsTask?.cancel()
        guard playback.isPlaying, !playback.isScrubbing else { return }
        hideControlsTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled, let self else { return }
            guard self.playback.isPlaying, !self.playback.isScrubbing else { return }
            self.setControlsVisible(false)
        }
    }

    // MARK: - 关闭 / 全屏 / 分享 / 投屏

    /// 左缘返回手势：直接回到上一级（不留在画中画）。
    private func handleEdgeBack() {
        finishDismiss(stopPlayback: true)
    }

    private func close() {
        // 还在播：交给系统画中画（和 SwiftUI 版一致），能起 PiP 就起。
        if playback.isReady, playback.isPlaying, !playback.didReachEnd {
            if MobilePiPSession.start(playback: playback, video: video) {
                model.closeVideo(bvid: video.bvid)
                finishDismiss(stopPlayback: false)
                return
            }
        }
        finishDismiss(stopPlayback: true)
    }

    private func finishDismiss(stopPlayback: Bool) {
        hideControlsTask?.cancel()
        progressTimer?.invalidate()
        if stopPlayback { playback.stop() }
        model.closeVideo(bvid: video.bvid)
        MobileOrientation.shared.setAllowsLandscape(false)
        onClose?()
        dismiss(animated: false)
    }

    private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
        guard let scene = view.window?.windowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
        setNeedsStatusBarAppearanceUpdate()
    }

    /// 分享：系统 `UIActivityViewController`（不目绘一行内容 / 标题 / 图标）。
    private func openShare() {
        guard presentedViewController == nil else { return }
        // 唤起前先暂停播放。
        playback.pause()
        var items: [Any] = [video.pageURL]
        let title = detail?.title ?? video.title
        if !title.isEmpty {
            items.insert(title, at: 0)
        }
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(activity, animated: true)
    }

    /// 播放设置（原来的自绘 sheet：倍速 / 自动连播 / 字幕 / 清晰度 / 弹幕设置）。
    private func openSettingsSheet() {
        guard presentedViewController == nil else { return }
        playback.pause()
        let sheetVC = MobilePlayerShareSheetViewController(
            video: video,
            detail: detail,
            playback: playback,
            model: model,
            onCast: { [weak self] in self?.openCastSheet() }
        )
        sheetVC.modalPresentationStyle = .pageSheet
        if let sheet = sheetVC.sheetPresentationController {
            // 半屏 sheet：约 62% 屏高，顶圆角 8，系统拖拽条藏掉（自绘）。
            sheet.detents = [.custom { context in context.maximumDetentValue * 0.62 }]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 8
        }
        present(sheetVC, animated: true)
    }

    /// 顶栏「⋯」：系统 action sheet（稍后再看 / 复制链接 / 不感兴趣 / 举报，取消在最上）。
    private func presentMoreSheet() {
        guard presentedViewController == nil else { return }
        playback.pause()

        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        // 取消按钮在最上（系统 action sheet 不给 cancelButtonItem，顺序就是列表顺序）。
        sheet.addAction(UIAlertAction(title: "取消", style: .default) { _ in })

        sheet.addAction(UIAlertAction(title: "稍后再看", style: .default) { [weak self] _ in
            guard let self else { return }
            Task { await self.model.addToWatchLater() }
        })

        sheet.addAction(UIAlertAction(title: "复制链接", style: .default) { [weak self] _ in
            guard let self else { return }
            UIPasteboard.general.string = self.video.pageURL.absoluteString
            self.model.showToast("链接已复制")
        })

        sheet.addAction(UIAlertAction(title: "不感兴趣", style: .default) { [weak self] _ in
            self?.model.showToast("已减少此类内容推荐")
        })

        sheet.addAction(UIAlertAction(title: "举报", style: .destructive) { [weak self] _ in
            self?.model.showToast("举报已提交")
        })

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.maxX - 40, y: 40, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }

    /// 投屏（系统）：弹系统路由选择器（AVRoutePickerView），不自绘设备列表。
    private func openSystemCast() {
        playback.pause()
        // 找不到系统路由控件时，回落到 App 自己的投屏设备列表。
        if !controls.presentRoutePicker() {
            openCastSheet()
        }
    }

    private func openCastSheet() {
        if let presented = presentedViewController {
            presented.dismiss(animated: true)
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, self.view.window != nil, self.presentedViewController == nil else { return }
            let sheetVC = MobileCastSheetViewController(video: self.video, playback: self.playback, cast: self.cast)
            sheetVC.modalPresentationStyle = .pageSheet
            if let sheet = sheetVC.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.prefersGrabberVisible = true
            }
            self.present(sheetVC, animated: true)
        }
    }
}

/// 操作栏的六格按钮：图标在上、说明文字在下，激活时统一换成主色（对应 SwiftUI 的 ActionCell）。
private final class ActionCellButton: UIButton {
    enum Glyph {
        case symbol(String)
        case coin
        case offline
        case share
    }

    private let glyphView: UIView
    private let captionLabel = UILabel()
    private let active: Bool

    init(glyph: Glyph, caption: String, accessibility: String, active: Bool) {
        self.active = active
        switch glyph {
        case .symbol(let name):
            let image = UIImageView(image: UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)))
            image.contentMode = .center
            glyphView = image
        case .coin:
            glyphView = PlayerGlyphView(kind: .coin, color: AppleUI.label2, size: 22)
        case .offline:
            glyphView = PlayerGlyphView(kind: .offline, color: AppleUI.label2, size: 22)
        case .share:
            glyphView = PlayerGlyphView(kind: .share, color: AppleUI.label2, size: 22)
        }
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let tint = active ? AppleUI.accent : AppleUI.label2
        if let image = glyphView as? UIImageView { image.tintColor = tint }
        if let custom = glyphView as? PlayerGlyphView { custom.setColor(tint) }
        glyphView.translatesAutoresizingMaskIntoConstraints = false

        captionLabel.text = caption
        captionLabel.font = AppleUI.font(AppleUI.Typeface.meta)
        captionLabel.textColor = tint
        captionLabel.textAlignment = .center
        captionLabel.adjustsFontSizeToFitWidth = true
        captionLabel.minimumScaleFactor = 0.8
        captionLabel.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [glyphView, captionLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 2),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -2),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        accessibilityLabel = accessibility
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.6 : (isEnabled ? 1 : 0.35)
        }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.35 }
    }
}
