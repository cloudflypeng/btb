import AVFoundation
import AVKit
import UIKit

/// 播放详情页（UIKit 版，设计规格 §18）。
///
/// 上半固定：自适应比例的视频画面（圆角 20、左右边距 12）+ 两个悬浮圆钮 + 详情卡
/// （标题 / 元数据 / UP 行 / 进度条 / 5 键控制行）。
/// 下半唯一滚动区：操作行 → 简介 → 发丝线 → 评论区，底部固定输入条（随键盘上移）。
/// 相关推荐整块删除，不再请求 `video.related`。
@MainActor
final class MobilePlayerViewController: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {

    let video: VideoItem
    let model: AppModel
    var onClose: (() -> Void)?

    private let playback = MobilePlaybackController()
    private let cast = MobileCastController()
    private let hudModel = MobilePlayerHUDModel()
    private var wait = MobileWaitMachine()
    private var waitLoop = ObservedValueLoop()

    // MARK: 上半：固定区

    private let videoContainer = UIView()
    private let surface = VideoSurfaceView()
    private let coverView = RemoteImageView()
    private let gestureView = MobilePlayerGestureView()
    private let feedback = MobilePlayerFeedbackView()
    private let failureOverlay = UIView()
    private let dismissButton = PlayerFloatingCircleButton(systemImage: "chevron.down", accessibilityLabel: "关闭")
    private let moreButton = PlayerFloatingCircleButton(systemImage: "ellipsis", accessibilityLabel: "更多")
    private let detailCard = PlayerDetailCardView()

    private var videoWidthConstraint: NSLayoutConstraint!
    private var videoHeightConstraint: NSLayoutConstraint!
    private var portraitConstraints: [NSLayoutConstraint] = []
    private var landscapeConstraints: [NSLayoutConstraint] = []
    private var videoAspect: CGFloat = 16.0 / 9.0
    private var lastCoverURL: URL?
    private var isLandscapeMode = false
    private var isFill = false

    // MARK: 下半：滚动区

    private let scrollPanel = UIView()
    private let grabber = UIView()
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let actionContainer = UIView()
    private let actionStack = UIStackView()
    private let descContainer = UIView()
    private let hairlineContainer = UIView()
    private let commentsContainer = UIStackView()
    private let inputBackground = UIView()
    private let inputBar = CommentPageInputBar()
    private var inputBarBottom: NSLayoutConstraint!

    private var actionSignature = ""
    private var descSignature = ""
    private var commentsSignature = ""
    private var isDescExpanded = false
    private var expandedComments: Set<Int64> = []
    private weak var commentsFooter: InfiniteFooterView?

    private let commentWait = MobileWaitMachine()
    private let commentWaitLoop = ObservedValueLoop()
    private var commentWaitPending: Bool?
    private var commentWaitFailed: Bool?

    private var commentText = ""
    private var replyTarget: VideoComment?
    private var keyboardOverlap: CGFloat = 0
    private var pendingContentOffset: CGPoint?

    private var progressTimer: Timer?
    private var isFinishing = false
    private var loginPresentationScheduled = false
    private var edgePan: UIScreenEdgePanGestureRecognizer!

    init(video: VideoItem, model: AppModel) {
        self.video = video
        self.model = model
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background

        buildVideoUpper()
        buildScrollPanel()
        wire()

        armPlayback()
        armModel()
        armWait()
        armCommentWait()

        start()
        applyModel()
        applyDetailWaitChange()
        applyPlayback()
        applyCommentBar()
        applyCommentState()
    }

    deinit {
        let loops = [waitLoop, commentWaitLoop]
        Task { @MainActor in loops.forEach { $0.stop() } }
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        MobileOrientation.shared.setAllowsLandscape(true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        MobileOrientation.shared.setAllowsLandscape(false)
        progressTimer?.invalidate()
        progressTimer = nil
        view.endEditing(true)
        if cast.hasTarget {
            let target = cast
            let controller = playback
            Task { @MainActor in
                await target.stop(playback: controller)
            }
        }
    }

    override var prefersStatusBarHidden: Bool { isLandscapeMode }
    override var prefersHomeIndicatorAutoHidden: Bool { isLandscapeMode }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { MobileOrientation.shared.mask }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateOrientationMode()
        updateVideoSize()
        updateInputBarLayout()
        if let offset = pendingContentOffset {
            pendingContentOffset = nil
            scrollView.layoutIfNeeded()
            let maxY = max(0, scrollView.contentSize.height + scrollView.contentInset.bottom - scrollView.bounds.height)
            scrollView.contentOffset = CGPoint(x: 0, y: min(offset.y, maxY))
        }
        triggerCommentsLoadMore()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.view.setNeedsLayout()
            self?.setNeedsStatusBarAppearanceUpdate()
        }, completion: { [weak self] _ in
            self?.view.layoutIfNeeded()
        })
    }

    // MARK: - 上半：画面 + 悬浮按钮 + 详情卡

    private func buildVideoUpper() {
        videoContainer.translatesAutoresizingMaskIntoConstraints = false
        videoContainer.backgroundColor = AppleUI.Role.surface3
        videoContainer.layer.cornerRadius = 20
        videoContainer.layer.cornerCurve = .continuous
        videoContainer.clipsToBounds = true
        view.addSubview(videoContainer)

        surface.translatesAutoresizingMaskIntoConstraints = false
        surface.onLayerReady = { [weak self] layer in self?.playback.attach(playerLayer: layer) }
        surface.onLayerReadyForDisplay = { [weak self] in self?.playback.markSurfaceReady() }
        videoContainer.addSubview(surface)

        coverView.translatesAutoresizingMaskIntoConstraints = false
        coverView.placeholderIcon = nil
        coverView.clipsToBounds = true
        videoContainer.addSubview(coverView)

        gestureView.translatesAutoresizingMaskIntoConstraints = false
        videoContainer.addSubview(gestureView)

        feedback.translatesAutoresizingMaskIntoConstraints = false
        videoContainer.addSubview(feedback)

        failureOverlay.translatesAutoresizingMaskIntoConstraints = false
        failureOverlay.backgroundColor = .clear
        failureOverlay.isHidden = true
        let failure = FailureStateView(onRetry: { [weak self] in self?.retryVideoRegion() })
        failureOverlay.addFilling(failure)
        videoContainer.addSubview(failureOverlay)

        for sub in [surface, coverView, gestureView, feedback, failureOverlay] {
            NSLayoutConstraint.activate([
                sub.topAnchor.constraint(equalTo: videoContainer.topAnchor),
                sub.leadingAnchor.constraint(equalTo: videoContainer.leadingAnchor),
                sub.trailingAnchor.constraint(equalTo: videoContainer.trailingAnchor),
                sub.bottomAnchor.constraint(equalTo: videoContainer.bottomAnchor),
            ])
        }

        dismissButton.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        moreButton.addAction(UIAction { [weak self] _ in self?.handleMoreTap() }, for: .touchUpInside)
        videoContainer.addSubview(dismissButton)
        videoContainer.addSubview(moreButton)
        NSLayoutConstraint.activate([
            // 命中区 44，视觉圆 36：圆距画面顶 / 左右各 12。
            dismissButton.topAnchor.constraint(equalTo: videoContainer.topAnchor, constant: 8),
            dismissButton.leadingAnchor.constraint(equalTo: videoContainer.leadingAnchor, constant: 8),
            moreButton.topAnchor.constraint(equalTo: videoContainer.topAnchor, constant: 8),
            moreButton.trailingAnchor.constraint(equalTo: videoContainer.trailingAnchor, constant: -8),
        ])

        videoWidthConstraint = videoContainer.widthAnchor.constraint(equalToConstant: 378)
        videoHeightConstraint = videoContainer.heightAnchor.constraint(equalToConstant: 213)
        portraitConstraints = [
            videoContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            videoContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            videoWidthConstraint,
            videoHeightConstraint,
        ]
        landscapeConstraints = [
            videoContainer.topAnchor.constraint(equalTo: view.topAnchor),
            videoContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ]
        NSLayoutConstraint.activate(portraitConstraints)

        detailCard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(detailCard)
        detailCard.onToggleFollow = { [weak self] in self?.handleFollowTap() }
        detailCard.onPlayPause = { [weak self] in self?.handlePlayPauseTap() }
        detailCard.onSeekBackward = { [weak self] in self?.handleSeekTap(-10) }
        detailCard.onSeekForward = { [weak self] in self?.handleSeekTap(10) }
        detailCard.onFullscreen = { [weak self] in self?.handleFullscreenTap() }
        detailCard.onCastTouch = { [weak self] in self?.playback.pause() }

        let progress = detailCard.progressView
        progress.onScrubBegan = { [weak self] in self?.playback.isScrubbing = true }
        progress.onScrubChanged = { [weak self] in
            guard let self else { return }
            self.playback.scrubTime = self.detailCard.progressView.currentScrubTime
        }
        progress.onScrubEnded = { [weak self] in self?.playback.finishScrub() }
        progress.onSeekFraction = { [weak self] fraction in
            guard let self else { return }
            let duration = self.effectiveDuration
            guard duration > 0 else { return }
            Task { await self.playback.seek(to: fraction * duration) }
        }
        progress.onStep = { [weak self] delta in self?.playback.seekBy(delta) }

        // 详情卡（画面下方 12，左右 12）与下半滚动区（与详情卡间距 12，占剩余高度）。
        let cardTop = detailCard.topAnchor.constraint(equalTo: videoContainer.bottomAnchor, constant: 12)
        let cardLeading = detailCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12)
        let cardTrailing = detailCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12)

        scrollPanel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollPanel)
        let panelTop = scrollPanel.topAnchor.constraint(equalTo: detailCard.bottomAnchor, constant: 12)
        panelTop.priority = .defaultHigh
        let panelLeading = scrollPanel.leadingAnchor.constraint(equalTo: view.leadingAnchor)
        let panelTrailing = scrollPanel.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        let panelBottom = scrollPanel.bottomAnchor.constraint(equalTo: view.bottomAnchor)

        portraitConstraints.append(contentsOf: [cardTop, cardLeading, cardTrailing, panelTop, panelLeading, panelTrailing, panelBottom])
        NSLayoutConstraint.activate([cardTop, cardLeading, cardTrailing, panelTop, panelLeading, panelTrailing, panelBottom])
    }

    // MARK: - 下半：滚动区

    private func buildScrollPanel() {
        scrollPanel.backgroundColor = AppleUI.Role.surface2
        scrollPanel.layer.cornerRadius = 24
        scrollPanel.layer.cornerCurve = .continuous
        scrollPanel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        scrollPanel.clipsToBounds = true

        // grabber 36×4，居中，12pt 高。
        let grabberArea = UIView()
        grabberArea.translatesAutoresizingMaskIntoConstraints = false
        scrollPanel.addSubview(grabberArea)
        grabber.translatesAutoresizingMaskIntoConstraints = false
        grabber.backgroundColor = AppleUI.Role.textTertiary
        grabber.layer.cornerRadius = 2
        grabber.layer.cornerCurve = .continuous
        grabberArea.addSubview(grabber)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.alwaysBounceVertical = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.keyboardDismissMode = .interactive
        scrollView.delegate = self
        scrollPanel.addSubview(scrollView)

        inputBackground.translatesAutoresizingMaskIntoConstraints = false
        inputBackground.backgroundColor = AppleUI.Role.background
        scrollPanel.addSubview(inputBackground)

        inputBar.translatesAutoresizingMaskIntoConstraints = false
        scrollPanel.addSubview(inputBar)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        let scrollTop = scrollView.topAnchor.constraint(equalTo: grabberArea.bottomAnchor)
        scrollTop.priority = .defaultHigh
        let scrollHeightZero = scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 0)
        scrollHeightZero.priority = .defaultLow
        NSLayoutConstraint.activate([
            grabberArea.topAnchor.constraint(equalTo: scrollPanel.topAnchor),
            grabberArea.leadingAnchor.constraint(equalTo: scrollPanel.leadingAnchor),
            grabberArea.trailingAnchor.constraint(equalTo: scrollPanel.trailingAnchor),
            grabberArea.heightAnchor.constraint(equalToConstant: 12),

            grabber.centerXAnchor.constraint(equalTo: grabberArea.centerXAnchor),
            grabber.centerYAnchor.constraint(equalTo: grabberArea.centerYAnchor),
            grabber.widthAnchor.constraint(equalToConstant: 36),
            grabber.heightAnchor.constraint(equalToConstant: 4),

            scrollTop,
            scrollHeightZero,
            scrollView.leadingAnchor.constraint(equalTo: scrollPanel.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: scrollPanel.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: scrollPanel.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            inputBar.leadingAnchor.constraint(equalTo: scrollPanel.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: scrollPanel.trailingAnchor),

            inputBackground.leadingAnchor.constraint(equalTo: scrollPanel.leadingAnchor),
            inputBackground.trailingAnchor.constraint(equalTo: scrollPanel.trailingAnchor),
            inputBackground.topAnchor.constraint(equalTo: inputBar.topAnchor),
            inputBackground.bottomAnchor.constraint(equalTo: scrollPanel.bottomAnchor),
        ])

        inputBarBottom = inputBar.bottomAnchor.constraint(equalTo: scrollPanel.bottomAnchor, constant: 0)
        inputBarBottom.isActive = true

        // 1) 操作行
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        actionStack.axis = .horizontal
        actionStack.alignment = .top
        // 四个 44pt 宽的项目等距分布：首项圆心在 16+22=38，末项圆心在 W-16-22，
        // 中间圆心等距（与页边 16 的控件行 / 简介对齐）。
        actionStack.distribution = .equalSpacing
        actionStack.spacing = 0
        actionContainer.translatesAutoresizingMaskIntoConstraints = false
        actionContainer.addSubview(actionStack)
        NSLayoutConstraint.activate([
            actionStack.topAnchor.constraint(equalTo: actionContainer.topAnchor, constant: 12),
            actionStack.leadingAnchor.constraint(equalTo: actionContainer.leadingAnchor, constant: 16),
            actionStack.trailingAnchor.constraint(equalTo: actionContainer.trailingAnchor, constant: -16),
            actionStack.bottomAnchor.constraint(equalTo: actionContainer.bottomAnchor, constant: -12),
        ])

        // 2) 简介（容器，隐藏时折叠不占位）
        descContainer.translatesAutoresizingMaskIntoConstraints = false
        descContainer.isHidden = true

        // 3) 发丝线
        hairlineContainer.translatesAutoresizingMaskIntoConstraints = false
        let hairline = UIView()
        hairline.translatesAutoresizingMaskIntoConstraints = false
        hairline.backgroundColor = AppleUI.Role.hairline
        hairlineContainer.addSubview(hairline)
        NSLayoutConstraint.activate([
            hairline.topAnchor.constraint(equalTo: hairlineContainer.topAnchor),
            hairline.bottomAnchor.constraint(equalTo: hairlineContainer.bottomAnchor),
            hairline.leadingAnchor.constraint(equalTo: hairlineContainer.leadingAnchor, constant: 16),
            hairline.trailingAnchor.constraint(equalTo: hairlineContainer.trailingAnchor, constant: -16),
            hairline.heightAnchor.constraint(equalToConstant: 0.5),
        ])

        // 4) 评论区
        commentsContainer.translatesAutoresizingMaskIntoConstraints = false
        commentsContainer.axis = .vertical
        commentsContainer.alignment = .fill
        commentsContainer.spacing = 8

        contentStack.addArrangedSubview(actionContainer)
        contentStack.addArrangedSubview(descContainer)
        contentStack.addArrangedSubview(hairlineContainer)
        contentStack.addArrangedSubview(commentsContainer)

        let bottomSpacer = UIView()
        bottomSpacer.translatesAutoresizingMaskIntoConstraints = false
        bottomSpacer.heightAnchor.constraint(equalToConstant: 12).isActive = true
        contentStack.addArrangedSubview(bottomSpacer)

        // 输入条回调
        inputBar.onTextChange = { [weak self] text in self?.commentText = text }
        inputBar.onSend = { [weak self] in self?.sendComment() }
        inputBar.onLogin = { [weak self] in self?.model.presentLogin() }
        inputBar.onCancelReply = { [weak self] in
            self?.replyTarget = nil
            self?.applyCommentBar()
        }
        // 未登录胶囊按规格 §18.2 / §13.1：17 品牌粉文字。
        if let loginButton = inputBar.subviews.compactMap({ $0 as? UIButton }).first(where: {
            ($0.title(for: .normal) ?? "") == "登录后评论"
        }) {
            loginButton.titleLabel?.font = AppleUI.font(size: 17, weight: .regular, textStyle: .body)
            loginButton.setTitleColor(AppleUI.Role.brand, for: .normal)
        }
    }

    // MARK: - 事件接线

    private func wire() {
        gestureView.playback = playback
        gestureView.hudModel = hudModel
        gestureView.controlsVisible = true
        // §18.2：整页不随下拉移动；竖向下滑不做收起。
        gestureView.allowsDismissDrag = false
        gestureView.allowsEdgeDismiss = false
        gestureView.onSingleTap = nil
        gestureView.onDoubleTap = { [weak self] zone in self?.handleDoubleTap(zone) }
        gestureView.onEdgeBack = { [weak self] in self?.handleEdgeBack() }
        gestureView.onPinch = { [weak self] magnification in self?.handlePinch(magnification) }

        hudModel.onChange = { [weak self] in
            guard let self else { return }
            self.feedback.apply(hud: self.hudModel.hud, zoom: self.hudModel.zoomLabel)
            let brightness = self.hudModel.videoBrightness
            self.surface.alpha = CGFloat(min(max(brightness, 0), 1))
        }

        // 左缘屏边返回：画面未就绪（加载 / 失败）时也能返回。
        edgePan = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleEdgePan(_:)))
        edgePan.edges = .left
        edgePan.cancelsTouchesInView = false
        edgePan.delegate = self
        view.addGestureRecognizer(edgePan)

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

    // MARK: - 数据加载

    private func start() {
        coverView.setImage(url: video.coverURL)
        lastCoverURL = video.coverURL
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
        updateProgressDisplay()
        detailCard.setPlaying(playback.isPlaying)
    }

    private func retryVideoRegion() {
        let detailFailed = detail == nil && (wait.phase == .failed || model.detailError != nil)
        if detailFailed {
            wait.retry()
            Task { await model.loadWatchPage(for: video, force: true) }
        }
        if playback.errorMessage != nil {
            Task { await playback.retry() }
        }
    }

    // MARK: - 模型 / 播放状态观察

    private func armWait() {
        waitLoop.run(
            read: { [weak self] in _ = self?.wait.phase },
            onChange: { [weak self] in self?.applyDetailWaitChange() }
        )
    }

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

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.detailBVID
            _ = self.model.detail?.title
            _ = self.model.detail?.desc
            _ = self.model.detail?.pic
            _ = self.model.detail?.owner?.name
            _ = self.model.detail?.owner?.face
            _ = self.model.detail?.stat?.view
            _ = self.model.detail?.stat?.danmaku
            _ = self.model.detail?.dimension?.width
            _ = self.model.detail?.dimension?.height
            _ = self.model.detail?.duration
            _ = self.model.isLoadingDetail
            _ = self.model.detailError
            _ = self.model.comments.count
            _ = self.model.commentTotal
            _ = self.model.commentsError
            _ = self.model.isLoadingComments
            _ = self.model.commentSort
            _ = self.model.isPostingComment
            _ = self.model.hasAccount
            _ = self.model.isLoginSheetPresented
            _ = self.model.relation?.like
            _ = self.model.relation?.coin
            _ = self.model.relation?.favorite
            _ = self.model.relation?.attention
            _ = self.model.favoriteFolders.count
            _ = self.model.watchLaterVideos.count
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        wait.update(pending: model.isLoadingDetail && detail == nil, failed: model.detailError != nil)
        updateVideoAspectFromDetail()
        updateCoverIfNeeded()
        refreshDetailCard()
        refreshActionRow()
        refreshDescription()
        refreshComments()
        applyCommentBar()
        applyVideoState()
        syncLoginPresentation()
    }

    private func applyPlayback() {
        if let player = playback.player {
            if surface.player !== player {
                surface.player = player
            }
        }
        surface.isFill = isFill
        surface.alpha = CGFloat(min(max(hudModel.videoBrightness, 0), 1))
        updateVideoAspectFromPlayer()
        refreshDetailCard()
        applyVideoState()
    }

    private func applyDetailWaitChange() {
        updateVideoAspectFromDetail()
        refreshDetailCard()
        applyVideoState()
    }

    /// 播放器是 fullScreen modal，根控制器的登录 sheet 不会在播放页上弹；
    /// 这里按 `model.isLoginSheetPresented` 直接弹 / 收登录 sheet。
    private func syncLoginPresentation() {
        if !model.isLoginSheetPresented {
            if let presented = presentedViewController, presented is MobileLoginViewController {
                presented.dismiss(animated: true)
            }
            return
        }
        guard !isFinishing, view.window != nil else { return }
        if let presented = presentedViewController {
            if presented is MobileLoginViewController { return }
            if !loginPresentationScheduled {
                loginPresentationScheduled = true
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    self?.loginPresentationScheduled = false
                    self?.syncLoginPresentation()
                }
            }
            return
        }
        let login = MobileLoginViewController()
        present(login, animated: true)
    }

    // MARK: - 上半状态

    private var detail: VideoInfoData? {
        model.detailBVID == video.bvid ? model.detail : nil
    }

    private var isDetailFailed: Bool {
        detail == nil && (wait.phase == .failed || model.detailError != nil)
    }

    private var isDetailLoading: Bool {
        detail == nil && !isDetailFailed
    }

    private var effectiveDuration: Double {
        if playback.duration > 0 { return playback.duration }
        if let duration = detail?.duration, duration > 0 { return Double(duration) }
        let parts = video.durationText.split(separator: ":").compactMap { Int($0) }
        if parts.count == 2 { return Double(parts[0] * 60 + parts[1]) }
        if parts.count == 3 { return Double(parts[0] * 3600 + parts[1] * 60 + parts[2]) }
        return 0
    }

    private func updateCoverIfNeeded() {
        let url = detail?.pic.flatMap { MediaURL.normalize($0) } ?? video.coverURL
        guard url != lastCoverURL else { return }
        lastCoverURL = url
        coverView.setImage(url: url)
    }

    private func updateVideoAspectFromDetail() {
        guard let width = detail?.dimension?.width, let height = detail?.dimension?.height,
              width > 0, height > 0 else { return }
        let ratio = CGFloat(width) / CGFloat(height)
        guard abs(ratio - videoAspect) > 0.001 else { return }
        videoAspect = ratio
        view.setNeedsLayout()
    }

    private func updateVideoAspectFromPlayer() {
        // 详情接口给了尺寸就用详情尺寸（避免流切换时画面比例跳变）。
        if let width = detail?.dimension?.width, let height = detail?.dimension?.height,
           width > 0, height > 0 { return }
        guard playback.isReady,
              let size = playback.player?.currentItem?.presentationSize,
              size.width > 1, size.height > 1 else { return }
        let ratio = size.width / size.height
        guard abs(ratio - videoAspect) > 0.001 else { return }
        videoAspect = ratio
        view.setNeedsLayout()
    }

    private func refreshDetailCard() {
        guard isViewLoaded else { return }
        let detail = self.detail
        let loading = isDetailLoading
        let controlsEnabled = !loading && playback.errorMessage == nil
        let title = detail?.title ?? video.title
        let upName = detail?.owner?.name ?? (video.ownerName.isEmpty ? "UP主" : video.ownerName)
        let views = detail?.stat?.view ?? video.viewCount
        let danmaku = detail?.stat?.danmaku ?? video.danmakuCount
        let dateText = PlayerDetailCopy.relativeDay(detail?.publishedAt ?? video.publishedAt)
        let avatarURL = MediaURL.normalize(detail?.owner?.face) ?? video.ownerFaceURL
        let ownerName = detail?.owner?.name ?? video.ownerName
        let followed = model.relation?.attention == true
        detailCard.configure(
            title: title,
            upName: upName,
            viewCount: views,
            danmakuCount: danmaku,
            dateText: dateText,
            avatarURL: avatarURL,
            ownerName: ownerName,
            followed: followed,
            loading: loading,
            controlsEnabled: controlsEnabled,
            isPlaying: playback.isPlaying
        )
        updateProgressDisplay()
    }

    private func updateProgressDisplay() {
        guard isViewLoaded else { return }
        let duration = effectiveDuration
        let elapsed = playback.isScrubbing ? playback.scrubTime : playback.currentTime
        detailCard.updateProgress(
            elapsed: max(elapsed, 0),
            duration: duration,
            scrubbing: playback.isScrubbing
        )
    }

    /// 画面区状态：加载 = 次级面圆角 20 占位块；失败 = 占位块 + 重试；就绪 = 画面 / 封面。
    private func applyVideoState() {
        guard isViewLoaded else { return }
        let loading = isDetailLoading
        let failed = isDetailFailed || playback.errorMessage != nil
        let placeholder = loading || failed

        videoContainer.backgroundColor = placeholder ? AppleUI.Role.surface3 : .black
        failureOverlay.isHidden = !failed
        gestureView.isUserInteractionEnabled = !placeholder
        surface.isHidden = placeholder
        coverView.isHidden = placeholder || playback.isReady
        coverView.alpha = playback.isReady ? 0 : 1
    }

    private func updateVideoSize() {
        guard !isLandscapeMode else { return }
        let available = max(view.bounds.width - 24, 1)
        let ratio = max(videoAspect, 0.1)
        let desiredHeight = available / ratio
        let maxHeight: CGFloat = 520
        let width: CGFloat
        let height: CGFloat
        if desiredHeight <= maxHeight {
            width = available
            height = desiredHeight
        } else {
            height = maxHeight
            width = maxHeight * ratio
        }
        if abs(videoWidthConstraint.constant - width) > 0.5 {
            videoWidthConstraint.constant = width
        }
        if abs(videoHeightConstraint.constant - height) > 0.5 {
            videoHeightConstraint.constant = height
        }
    }

    private func updateOrientationMode() {
        let landscape = view.bounds.width > view.bounds.height
        guard landscape != isLandscapeMode else { return }
        isLandscapeMode = landscape
        if landscape {
            NSLayoutConstraint.deactivate(portraitConstraints)
            NSLayoutConstraint.activate(landscapeConstraints)
            detailCard.isHidden = true
            scrollPanel.isHidden = true
            videoContainer.layer.cornerRadius = 0
            moreButton.setIcon("arrow.down.right.and.arrow.up.left", accessibilityLabel: "退出全屏")
            view.endEditing(true)
        } else {
            NSLayoutConstraint.deactivate(landscapeConstraints)
            NSLayoutConstraint.activate(portraitConstraints)
            detailCard.isHidden = false
            scrollPanel.isHidden = false
            videoContainer.layer.cornerRadius = 20
            moreButton.setIcon("ellipsis", accessibilityLabel: "更多")
        }
        setNeedsStatusBarAppearanceUpdate()
        view.setNeedsLayout()
    }

    // MARK: - 操作行 / 简介

    private func refreshActionRow() {
        guard isViewLoaded else { return }
        let liked = model.relation?.like == true
        let coined = model.relation?.coin ?? 0
        let favorited = model.relation?.favorite == true
        let folderKey = model.favoriteFolders.map { "\($0.id):\($0.title)" }.joined(separator: ",")
        let signature = "\(liked)|\(coined)|\(favorited)|\(model.hasAccount)|\(folderKey)"
        guard signature != actionSignature else { return }
        actionSignature = signature

        actionStack.arrangedSubviews.forEach {
            actionStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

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
        actionStack.addArrangedSubview(likeButton)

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
        actionStack.addArrangedSubview(coinButton)

        let favoriteButton = PlayerDetailActionButton(
            glyph: .symbol(favorited ? "star.fill" : "star"),
            caption: "收藏",
            active: favorited
        )
        favoriteButton.showsMenuAsPrimaryAction = true
        favoriteButton.menu = makeFavoriteMenu()
        actionStack.addArrangedSubview(favoriteButton)

        let shareButton = PlayerDetailActionButton(glyph: .share, caption: "分享", active: false) { [weak self] in
            self?.openShare()
        }
        actionStack.addArrangedSubview(shareButton)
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

    private func refreshDescription() {
        guard isViewLoaded else { return }
        let text = (detail?.desc ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let signature = "\(text)|\(isDescExpanded)"
        guard signature != descSignature else { return }
        let offset = scrollView.contentOffset
        descSignature = signature
        descContainer.subviews.forEach { $0.removeFromSuperview() }
        guard !text.isEmpty else {
            descContainer.isHidden = true
            restoreContentOffset(offset)
            return
        }
        descContainer.isHidden = false
        let view = PlayerDetailDescView(
            text: text,
            expanded: isDescExpanded,
            showsToggle: text.count > 80
        )
        view.onToggleExpand = { [weak self] in
            guard let self else { return }
            self.isDescExpanded.toggle()
            self.refreshDescription()
        }
        view.translatesAutoresizingMaskIntoConstraints = false
        descContainer.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: descContainer.topAnchor),
            view.leadingAnchor.constraint(equalTo: descContainer.leadingAnchor, constant: 16),
            view.trailingAnchor.constraint(equalTo: descContainer.trailingAnchor, constant: -16),
            view.bottomAnchor.constraint(equalTo: descContainer.bottomAnchor, constant: -12),
        ])
        pendingContentOffset = offset
    }

    // MARK: - 评论区

    private func armCommentWait() {
        commentWaitLoop.run(
            read: { [weak self] in _ = self?.commentWait.phase },
            onChange: { [weak self] in self?.refreshComments() }
        )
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

    private func phaseKey(_ phase: MobileWaitPhase) -> String {
        switch phase {
        case .idle: return "idle"
        case .waiting: return "waiting"
        case .skeleton: return "skeleton"
        case .failed: return "failed"
        }
    }

    private func refreshComments() {
        guard isViewLoaded else { return }
        syncCommentWait()
        let commentKey = model.comments.map {
            "\($0.id):\($0.isLiked ? 1 : 0):\($0.likeCount):\($0.replyCount):\($0.message.count)"
        }.joined(separator: ",")
        let signature = [
            commentKey,
            "\(model.commentTotal)",
            "\(model.commentSort)",
            model.hasAccount ? "1" : "0",
            model.isPostingComment ? "1" : "0",
            expandedComments.sorted().map { "\($0)" }.joined(separator: ","),
            model.commentsError ?? "-",
            model.isLoadingComments ? "1" : "0",
            phaseKey(commentWait.phase),
        ].joined(separator: "|")
        guard signature != commentsSignature else { return }
        let offset = scrollView.contentOffset
        commentsSignature = signature
        rebuildComments()
        pendingContentOffset = offset
    }

    private func rebuildComments() {
        commentsContainer.arrangedSubviews.forEach {
            commentsContainer.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let header = PlayerCommentsHeaderView(total: model.commentTotal, sort: model.commentSort) { [weak self] sort in
            guard let self else { return }
            Task { await self.model.setCommentSort(sort) }
        }
        header.onOpenAll = { [weak self] in self?.openAllComments() }
        commentsContainer.addArrangedSubview(padded(header, leading: 16, trailing: 16))

        switch commentWait.phase {
        case .failed:
            if model.comments.isEmpty {
                let box = UIView()
                box.heightAnchor.constraint(equalToConstant: 96).isActive = true
                box.addFilling(FailureStateView(onRetry: { [weak self] in self?.retryComments() }))
                commentsContainer.addArrangedSubview(padded(box, top: 0, bottom: 0))
            } else {
                commentsContainer.addArrangedSubview(padded(makeCommentsList(), top: 0, bottom: 0))
                commentsContainer.addArrangedSubview(makeCommentsFooter())
            }
        case .skeleton:
            commentsContainer.addArrangedSubview(padded(PlayerCommentSkeletonView(), top: 0, bottom: 0))
        case .waiting:
            let box = UIView()
            box.heightAnchor.constraint(equalToConstant: 40).isActive = true
            commentsContainer.addArrangedSubview(box)
        case .idle:
            if model.comments.isEmpty {
                let empty = PlayerCommentEmptyView(
                    title: "还没有评论，来说两句",
                    onAction: { [weak self] in self?.commentEmptyAction() }
                )
                commentsContainer.addArrangedSubview(padded(empty, top: 0, bottom: 0))
            } else {
                commentsContainer.addArrangedSubview(padded(makeCommentsList(), top: 0, bottom: 0))
                commentsContainer.addArrangedSubview(makeCommentsFooter())
            }
        }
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

    /// 无限滚动页脚三态：加载中转圈 / 重试 / 没有更多了。
    private func makeCommentsFooter() -> UIView {
        let footer = InfiniteFooterView(
            onLoadMore: { [weak self] in
                guard let self else { return }
                Task { await self.model.loadMoreComments() }
            },
            loadingText: "正在加载更多…",
            retryText: "加载失败，请重试",
            spinnerSize: 13
        )
        footer.update(
            isLoading: model.isLoadingComments,
            hasMore: model.comments.count < model.commentTotal,
            failed: model.commentsError != nil,
            endText: "没有更多了"
        )
        commentsFooter = footer
        let wrap = padded(footer, top: 0, bottom: 0)
        return wrap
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
            self.refreshComments()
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

    /// 左右留白的包装容器。
    private func padded(_ content: UIView, leading: CGFloat = 16, trailing: CGFloat = 16, top: CGFloat = 0, bottom: CGFloat = 0) -> UIView {
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: leading),
            content.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -trailing),
            content.topAnchor.constraint(equalTo: wrap.topAnchor, constant: top),
            content.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -bottom),
        ])
        return wrap
    }

    private func restoreContentOffset(_ offset: CGPoint) {
        pendingContentOffset = offset
    }

    /// 「重试」：立刻回到骨架态（请求状态机自己管超时），再发一次。
    private func retryComments() {
        commentWait.retry()
        Task { await model.reloadComments() }
    }

    /// 滚到接近底部时加载下一页。
    private func triggerCommentsLoadMore() {
        guard let footer = commentsFooter else { return }
        let distance = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if distance < 240 {
            footer.triggerIfNeeded()
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === self.scrollView else { return }
        triggerCommentsLoadMore()
    }

    // MARK: - 评论输入

    /// 刷新输入栏（登录态 / 回复目标 / 发送状态）。
    private func applyCommentBar() {
        inputBar.update(
            loggedIn: model.hasAccount,
            replyTarget: replyTarget,
            isPosting: model.isPostingComment
        )
    }

    private func applyCommentState() {
        applyCommentBar()
    }

    /// 空态的「来发第一条评论」：已登录聚焦输入框，未登录拉登录。
    private func commentEmptyAction() {
        if model.hasAccount {
            inputBar.focusInput()
        } else {
            model.presentLogin()
        }
    }

    /// 点「回复」：把这条根评论设为回复目标并聚焦输入框。
    private func beginReply(to comment: VideoComment) {
        guard model.hasAccount else {
            model.presentLogin()
            return
        }
        replyTarget = comment
        applyCommentBar()
        inputBar.focusInput()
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
                self.inputBar.setText("")
                self.applyCommentBar()
                self.inputBar.dismissKeyboard()
            }
        }
    }

    // MARK: - 键盘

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
        updateInputBarLayout()
        let options = UIView.AnimationOptions(rawValue: UInt(curve << 16))
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.view.layoutIfNeeded()
        }
    }

    /// 输入条贴滚动区底部（避开 Home 指示条），随键盘上移；滚动区底部 inset = 输入条高 + 底部安全区 / 键盘。
    private func updateInputBarLayout() {
        guard isViewLoaded else { return }
        let safeBottom = view.safeAreaInsets.bottom
        let bottomInset = keyboardOverlap > 0 ? 0 : safeBottom
        let constant = -(keyboardOverlap + bottomInset)
        if abs(inputBarBottom.constant - constant) > 0.5 {
            inputBarBottom.constant = constant
        }
        let inset = CommentPageInputBar.contentHeight + keyboardOverlap + bottomInset
        if abs(scrollView.contentInset.bottom - inset) > 0.5 {
            scrollView.contentInset.bottom = inset
            scrollView.verticalScrollIndicatorInsets.bottom = inset
        }
    }

    // MARK: - 画面手势 / 控制

    private func handleDoubleTap(_ zone: MobilePlayerDoubleTapZone) {
        guard playback.isReady else { return }
        switch zone {
        case .rewind: playback.seekBy(-10)
        case .forward: playback.seekBy(10)
        case .toggle: playback.togglePlayback()
        }
    }

    private func handlePinch(_ magnification: CGFloat) {
        guard playback.isReady else { return }
        let shouldFill = magnification > 1.05 ? true : (magnification < 0.95 ? false : !isFill)
        isFill = shouldFill
        surface.isFill = shouldFill
        hudModel.showZoom(shouldFill ? "填充屏幕" : "适应屏幕")
        MobileHaptics.selection()
    }

    private func handlePlayPauseTap() {
        guard playback.player != nil else { return }
        playback.togglePlayback()
        MobileHaptics.selection()
        tick()
    }

    private func handleSeekTap(_ delta: Double) {
        playback.seekBy(delta)
        MobileHaptics.light()
        tick()
    }

    private func handleFollowTap() {
        if model.hasAccount {
            Task { await model.toggleFollow() }
        } else {
            model.presentLogin(reason: LoginCopy.followUP)
        }
    }

    private func handleFullscreenTap() {
        requestOrientation(isLandscapeMode ? .portrait : .landscapeRight)
    }

    private func handleMoreTap() {
        if isLandscapeMode {
            requestOrientation(.portrait)
        } else {
            presentMoreSheet()
        }
    }

    private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
        guard let scene = view.window?.windowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
        setNeedsStatusBarAppearanceUpdate()
    }

    // MARK: - 关闭 / 分享 / 更多 / 投屏

    /// 左缘返回手势：直接回到上一级。
    private func handleEdgeBack() {
        finishDismiss(stopPlayback: true)
    }

    @objc private func handleEdgePan(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        switch recognizer.state {
        case .ended:
            let translation = recognizer.translation(in: view)
            let velocity = recognizer.velocity(in: view)
            if translation.x > 60 || velocity.x > 500 {
                handleEdgeBack()
            }
        default:
            break
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === edgePan || other === edgePan
    }

    private func close() {
        // 还在播：交给系统画中画（和旧版一致），能起 PiP 就起。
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
        guard !isFinishing else { return }
        isFinishing = true
        progressTimer?.invalidate()
        progressTimer = nil
        if stopPlayback { playback.stop() }
        model.closeVideo(bvid: video.bvid)
        MobileOrientation.shared.setAllowsLandscape(false)
        onClose?()
        dismiss(animated: false)
    }

    /// 分享：系统 `UIActivityViewController`（不自绘任何行）。
    private func openShare() {
        guard presentedViewController == nil else { return }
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

    /// 右上「⋯」：系统 action sheet（取消 / 稍后再看 / 复制链接 / 不感兴趣 / 缓存 / 举报）。
    private func presentMoreSheet() {
        guard presentedViewController == nil else { return }
        playback.pause()

        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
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
        sheet.addAction(UIAlertAction(title: "缓存", style: .default) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self?.presentDownloadQualitySheet()
            }
        })
        sheet.addAction(UIAlertAction(title: "举报", style: .destructive) { [weak self] _ in
            self?.model.showToast("举报已提交")
        })

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            let rect = moreButton.convert(moreButton.bounds, to: view)
            popover.sourceRect = rect
        }
        present(sheet, animated: true)
    }

    private func presentDownloadQualitySheet() {
        guard presentedViewController == nil else { return }
        let sheet = UIAlertController(title: "下载清晰度", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "取消", style: .default) { _ in })
        let qualities: [Int64] = [127, 126, 125, 120, 116, 112, 80, 74, 64, 32, 16]
        for qn in qualities {
            sheet.addAction(UIAlertAction(title: DownloadJob.qualityLabel(Int(qn)), style: .default) { [weak self] _ in
                guard let self else { return }
                Task { await self.model.startDownload(for: self.video, detail: self.detail, qn: qn) }
            })
        }
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }

    /// 「全部 N ›」：打开独立评论页。
    private func openAllComments() {
        guard presentedViewController == nil else { return }
        view.endEditing(true)
        let page = MobileCommentListViewController(video: video, model: model)
        let nav = UINavigationController(rootViewController: page)
        nav.navigationBar.prefersLargeTitles = true
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }
}
