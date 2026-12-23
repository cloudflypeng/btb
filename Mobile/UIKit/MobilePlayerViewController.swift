import AVFoundation
import AVKit
import UIKit

/// 播放页（UIKit 版）：视频画布 + 控制层 + 手势 + 信息区（简介 / 评论）+ 相关推荐。
///
/// 对应的 SwiftUI 原件是 `MobilePlayerView.swift`；播放控制、清晰度、字幕、弹幕、
/// 投屏、进度全部走 `MobilePlaybackController`。
@MainActor
final class MobilePlayerViewController: UIViewController {

    let video: VideoItem
    let model: AppModel
    var onClose: (() -> Void)?

    private let playback = MobilePlaybackController()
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
    private var infoTab: PlayerInfoTab = .intro
    private var isTitleExpanded = false
    private var isDescExpanded = false
    private var isFill = false

    // 控制层显隐
    private var controlsVisible = true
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

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildCanvas()
        buildInfo()
        wire()
        armPlayback()
        armModel()
        start()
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
    }

    override var prefersStatusBarHidden: Bool { landscape }
    override var prefersHomeIndicatorAutoHidden: Bool { landscape }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { MobileOrientation.shared.mask }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layout()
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
        } else {
            let top = view.safeAreaInsets.top
            let canvasHeight = (bounds.width * 9 / 16).rounded()
            canvas.frame = CGRect(x: 0, y: top, width: bounds.width, height: canvasHeight)
            infoScroll.isHidden = false
            infoScroll.frame = CGRect(x: 0, y: top + canvasHeight, width: bounds.width, height: max(bounds.height - top - canvasHeight, 0))
        }
        gestureView.allowsDismissDrag = !isLandscape
        gestureView.allowsEdgeDismiss = isLandscape
        controls.isFullscreen = isLandscape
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
    }

    private func rebuildInfo() {
        infoStack.arrangedSubviews.forEach {
            infoStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        infoStack.addArrangedSubview(makeInfoTabs())
        if infoTab == .intro {
            infoStack.addArrangedSubview(makeIntroSection())
        } else {
            infoStack.addArrangedSubview(makeCommentsSection())
        }
        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 28).isActive = true
        infoStack.addArrangedSubview(spacer)
    }

    private func makeInfoTabs() -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let intro = tabButton("简介", selected: infoTab == .intro) { [weak self] in self?.selectTab(.intro) }
        let commentsTitle = model.commentTotal > 0 ? "评论 \(MobileFormat.count(model.commentTotal))" : "评论"
        let comments = tabButton(commentsTitle, selected: infoTab == .comments) { [weak self] in self?.selectTab(.comments) }

        let danmaku = UIControl()
        danmaku.translatesAutoresizingMaskIntoConstraints = false
        danmaku.backgroundColor = BiliUI.canvasAlt
        danmaku.layer.cornerRadius = 19
        danmaku.addTarget(self, action: #selector(toggleDanmaku), for: .touchUpInside)
        let glyph = PlayerGlyphView(kind: .danmaku, color: BiliUI.ink2, size: 20)
        danmaku.addSubview(glyph)
        NSLayoutConstraint.activate([
            glyph.centerXAnchor.constraint(equalTo: danmaku.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: danmaku.centerYAnchor),
            danmaku.widthAnchor.constraint(equalToConstant: 38),
            danmaku.heightAnchor.constraint(equalToConstant: 38),
        ])
        danmaku.accessibilityLabel = "弹幕开关"
        danmaku.accessibilityValue = playback.danmakuEnabled ? "开" : "关"

        let stack = UIStackView(arrangedSubviews: [intro, comments, UIView(), danmaku])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(stack)

        let sep = UIView()
        sep.backgroundColor = AppleUI.sep
        sep.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(sep)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -9),
            stack.topAnchor.constraint(equalTo: row.topAnchor),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -0.5),
            row.heightAnchor.constraint(equalToConstant: 44),
            sep.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            sep.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            sep.heightAnchor.constraint(equalToConstant: 0.5),
            comments.widthAnchor.constraint(equalTo: intro.widthAnchor),
        ])
        // 「评论」与「简介」之间空 34：用 leading 约束代替。
        comments.leadingAnchor.constraint(equalTo: intro.trailingAnchor, constant: 34).isActive = true
        return row
    }

    private func tabButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = AppleUI.font(size: 15, weight: selected ? .semibold : .regular)
        button.setTitleColor(selected ? BiliUI.pink : AppleUI.label2, for: .normal)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.accessibilityTraits = selected ? [.button, .selected] : .button
        if selected {
            let underline = UIView()
            underline.backgroundColor = BiliUI.pink
            underline.layer.cornerRadius = 1.5
            underline.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(underline)
            NSLayoutConstraint.activate([
                underline.widthAnchor.constraint(equalToConstant: 20),
                underline.heightAnchor.constraint(equalToConstant: 3),
                underline.centerXAnchor.constraint(equalTo: button.centerXAnchor),
                underline.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -3),
            ])
        }
        return button
    }

    private func selectTab(_ tab: PlayerInfoTab) {
        guard infoTab != tab else { return }
        infoTab = tab
        if tab == .comments, model.comments.isEmpty, !model.isLoadingComments {
            Task { await model.reloadComments() }
        }
        rebuildInfo()
    }

    @objc private func toggleDanmaku() {
        playback.danmakuEnabled.toggle()
        MobileHaptics.light()
        rebuildInfo()
    }

    private var detail: VideoInfoData? {
        model.detailBVID == video.bvid ? model.detail : nil
    }

    // MARK: 简介

    private func makeIntroSection() -> UIView {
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

        // 标题
        let titleRow = UIView()
        let title = UILabel(
            text: detail?.title ?? video.title,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label,
            lines: isTitleExpanded ? 0 : 3
        )
        title.translatesAutoresizingMaskIntoConstraints = false
        titleRow.addSubview(title)
        let expand = UIButton(type: .system)
        expand.translatesAutoresizingMaskIntoConstraints = false
        expand.setImage(UIImage(systemName: isTitleExpanded ? "chevron.up" : "chevron.down",
                                 withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)), for: .normal)
        expand.tintColor = AppleUI.label3
        expand.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.isTitleExpanded.toggle()
            self.rebuildInfo()
        }, for: .touchUpInside)
        expand.accessibilityLabel = isTitleExpanded ? "收起标题" : "展开标题"
        titleRow.addSubview(expand)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: titleRow.topAnchor, constant: 8),
            title.leadingAnchor.constraint(equalTo: titleRow.leadingAnchor, constant: 20),
            title.trailingAnchor.constraint(equalTo: expand.leadingAnchor, constant: -8),
            title.bottomAnchor.constraint(equalTo: titleRow.bottomAnchor, constant: -4),
            expand.topAnchor.constraint(equalTo: titleRow.topAnchor),
            expand.trailingAnchor.constraint(equalTo: titleRow.trailingAnchor, constant: -8),
            expand.widthAnchor.constraint(equalToConstant: 44),
            expand.heightAnchor.constraint(equalToConstant: 44),
        ])
        container.addArrangedSubview(titleRow)

        // 数据行
        let views = detail?.stat?.view ?? video.viewCount
        let danmaku = detail?.stat?.danmaku ?? video.danmakuCount
        var statParts: [String] = []
        if views > 0 { statParts.append("\(MobileFormat.count(views))播放") }
        if danmaku > 0 { statParts.append("\(MobileFormat.count(danmaku))弹幕") }
        if let date = detail?.publishedAt ?? video.publishedAt {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "yyyy年M月d日 HH:mm"
            statParts.append(formatter.string(from: date))
        } else if !(detail?.publishedAgoText ?? video.publishedAgoText).isEmpty {
            statParts.append(detail?.publishedAgoText ?? video.publishedAgoText)
        }
        let stats = UILabel(text: statParts.joined(separator: " · "),
                            font: AppleUI.font(AppleUI.Typeface.meta, numeric: true),
                            color: AppleUI.label3, lines: 1)
        stats.translatesAutoresizingMaskIntoConstraints = false
        let statsWrap = UIView()
        statsWrap.addSubview(stats)
        NSLayoutConstraint.activate([
            stats.leadingAnchor.constraint(equalTo: statsWrap.leadingAnchor, constant: 20),
            stats.trailingAnchor.constraint(lessThanOrEqualTo: statsWrap.trailingAnchor, constant: -20),
            stats.topAnchor.constraint(equalTo: statsWrap.topAnchor, constant: 2),
            stats.bottomAnchor.constraint(equalTo: statsWrap.bottomAnchor, constant: -4),
        ])
        container.addArrangedSubview(statsWrap)

        // UP 行
        container.addArrangedSubview(makeOwnerRow())

        // 操作栏
        container.addArrangedSubview(makeActionBar())

        // 简介
        if let desc = detail?.desc, !desc.isEmpty {
            let descLabel = UILabel(
                text: desc,
                font: AppleUI.font(AppleUI.Typeface.body),
                color: AppleUI.label2,
                lines: isDescExpanded ? 0 : 2
            )
            descLabel.translatesAutoresizingMaskIntoConstraints = false
            let wrap = UIView()
            wrap.addSubview(descLabel)
            NSLayoutConstraint.activate([
                descLabel.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 20),
                descLabel.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -20),
                descLabel.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 4),
                descLabel.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -8),
            ])
            let tap = UITapGestureRecognizer(target: self, action: #selector(toggleDesc))
            wrap.addGestureRecognizer(tap)
            container.addArrangedSubview(wrap)
        }

        // 相关推荐
        let relatedHeader = UILabel(text: "相关推荐", font: AppleUI.font(AppleUI.Typeface.cardTitle), color: AppleUI.label)
        let headerWrap = UIView()
        relatedHeader.translatesAutoresizingMaskIntoConstraints = false
        headerWrap.addSubview(relatedHeader)
        NSLayoutConstraint.activate([
            relatedHeader.leadingAnchor.constraint(equalTo: headerWrap.leadingAnchor, constant: 20),
            relatedHeader.topAnchor.constraint(equalTo: headerWrap.topAnchor, constant: 12),
            relatedHeader.bottomAnchor.constraint(equalTo: headerWrap.bottomAnchor, constant: -8),
        ])
        container.addArrangedSubview(headerWrap)

        if model.relatedVideos.isEmpty {
            let empty = UILabel(text: "暂无相关推荐", font: AppleUI.font(AppleUI.Typeface.caption), color: AppleUI.label3, alignment: .center)
            empty.heightAnchor.constraint(equalToConstant: 64).isActive = true
            container.addArrangedSubview(empty)
        } else {
            let list = UIStackView()
            list.axis = .vertical
            list.spacing = 10
            list.isLayoutMarginsRelativeArrangement = true
            list.layoutMargins = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
            for related in model.relatedVideos.prefix(8) {
                list.addArrangedSubview(makeRelatedRow(related))
            }
            container.addArrangedSubview(list)
        }

        return container
    }

    @objc private func toggleDesc() {
        isDescExpanded.toggle()
        rebuildInfo()
    }

    private func makeOwnerRow() -> UIView {
        let row = UIView()
        let avatarURL = MediaURL.normalize(detail?.owner?.face) ?? video.ownerFaceURL
        let avatar = AvatarImageView(url: avatarURL, size: 40)
        row.addSubview(avatar)
        let name = UILabel(text: detail?.owner?.name ?? (video.ownerName.isEmpty ? "UP主" : video.ownerName),
                           font: AppleUI.font(AppleUI.Typeface.cardTitle), color: AppleUI.label)
        let followed = model.relation?.attention == true
        let up = model.activeUP
        let sublineText: String = {
            if let up, up.follower > 0 || up.archiveCount > 0 {
                return "\(MobileFormat.count(up.follower))粉丝 · \(MobileFormat.count(up.archiveCount))视频"
            }
            return "UP主"
        }()
        let subline = UILabel(text: sublineText, font: AppleUI.font(AppleUI.Typeface.meta), color: AppleUI.label3)
        let nameStack = UIStackView(arrangedSubviews: [name, subline])
        nameStack.axis = .vertical
        nameStack.spacing = 2
        nameStack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(nameStack)

        let follow = UIButton(type: .system)
        follow.translatesAutoresizingMaskIntoConstraints = false
        follow.setTitle(followed ? "已关注" : "＋ 关注", for: .normal)
        follow.titleLabel?.font = AppleUI.font(AppleUI.Typeface.body)
        follow.setTitleColor(followed ? AppleUI.label2 : .white, for: .normal)
        if followed {
            follow.backgroundColor = .clear
            follow.layer.borderWidth = 1
            follow.layer.borderColor = AppleUI.label2.cgColor
        } else {
            follow.backgroundColor = AppleUI.accent
        }
        follow.layer.cornerRadius = 12
        follow.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        follow.heightAnchor.constraint(equalToConstant: 24).isActive = true
        follow.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if self.model.hasAccount {
                Task { await self.model.toggleFollow() }
            } else {
                self.model.presentLogin(reason: LoginCopy.followUP)
            }
        }, for: .touchUpInside)
        row.addSubview(follow)

        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 20),
            avatar.topAnchor.constraint(equalTo: row.topAnchor, constant: 8),
            avatar.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -8),
            nameStack.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            nameStack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            nameStack.trailingAnchor.constraint(lessThanOrEqualTo: follow.leadingAnchor, constant: -8),
            follow.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -20),
            follow.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    private func makeActionBar() -> UIView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.alignment = .top
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 4, left: 20, bottom: 12, right: 20)

        let liked = model.relation?.like == true
        let likedCell = ActionCellButton(glyph: .symbol(liked ? "hand.thumbsup.fill" : "hand.thumbsup"),
                                         caption: liked ? "已点赞" : "点赞",
                                         accessibility: liked ? "已点赞" : "点赞",
                                         active: liked)
        likedCell.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if self.model.hasAccount { Task { await self.model.toggleLike() } } else { self.model.presentLogin() }
        }, for: .touchUpInside)
        stack.addArrangedSubview(likedCell)

        let coined = model.relation?.coin ?? 0
        let coinCell = ActionCellButton(glyph: .coin, caption: "投币", accessibility: "投币", active: coined > 0)
        coinCell.showsMenuAsPrimaryAction = true
        coinCell.menu = UIMenu(children: [
            UIAction(title: "投 1 枚") { [weak self] _ in
                Task { await self?.model.addCoin(multiply: 1) }
            },
            UIAction(title: "投 2 枚", attributes: coined >= 2 ? .disabled : []) { [weak self] _ in
                Task { await self?.model.addCoin(multiply: 2) }
            },
        ])
        coinCell.isEnabled = coined < 2
        stack.addArrangedSubview(coinCell)

        let favorited = model.relation?.favorite == true
        let favCell = ActionCellButton(glyph: .symbol(favorited ? "star.fill" : "star"),
                                       caption: "收藏",
                                       accessibility: "收藏",
                                       active: favorited)
        favCell.showsMenuAsPrimaryAction = true
        favCell.menu = makeFavoriteMenu()
        stack.addArrangedSubview(favCell)

        let saved = model.watchLaterVideos.contains(video.bvid)
        let laterCell = ActionCellButton(glyph: .symbol(saved ? "clock.fill" : "clock"),
                                         caption: "稍后再看",
                                         accessibility: saved ? "已添加稍后看" : "稍后看",
                                         active: saved)
        laterCell.addAction(UIAction { [weak self] _ in
            Task { await self?.model.addToWatchLater() }
        }, for: .touchUpInside)
        stack.addArrangedSubview(laterCell)

        if let job = model.downloadJob(for: video) {
            let symbol: String
            if job.isCompleted { symbol = "checkmark.circle.fill" }
            else if job.isPaused || job.isFailed { symbol = "arrow.clockwise.circle" }
            else { symbol = "pause.circle" }
            let cell = ActionCellButton(glyph: .symbol(symbol), caption: "缓存", accessibility: "缓存", active: job.isCompleted)
            cell.accessibilityValue = job.isCompleted ? "已缓存" : job.isPaused ? "已暂停" : job.isFailed ? "重试" : "\(Int(job.progress * 100))%"
            cell.addAction(UIAction { [weak self] _ in
                Task { await self?.handleDownloadTap(job) }
            }, for: .touchUpInside)
            stack.addArrangedSubview(cell)
        } else {
            let cell = ActionCellButton(glyph: .offline, caption: "缓存", accessibility: "缓存", active: false)
            cell.showsMenuAsPrimaryAction = true
            let qualities: [Int64] = [127, 126, 125, 120, 116, 112, 80, 74, 64, 32, 16]
            let actions = qualities.map { qn in
                UIAction(title: DownloadJob.qualityLabel(Int(qn))) { [weak self] _ in
                    guard let self else { return }
                    Task { await self.model.startDownload(for: self.video, detail: self.detail, qn: qn) }
                }
            }
            cell.menu = UIMenu(title: "下载清晰度", children: actions)
            stack.addArrangedSubview(cell)
        }

        let shareCell = ActionCellButton(glyph: .share, caption: "分享", accessibility: "分享", active: false)
        shareCell.addAction(UIAction { [weak self] _ in self?.openShare() }, for: .touchUpInside)
        stack.addArrangedSubview(shareCell)

        return stack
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

    private func makeRelatedRow(_ related: VideoItem) -> UIView {
        let control = UIControl()
        control.translatesAutoresizingMaskIntoConstraints = false
        control.addAction(UIAction { [weak self] _ in
            self?.playRelated(related)
        }, for: .touchUpInside)

        let cover = RemoteImageView()
        cover.placeholderIcon = "play.rectangle"
        cover.layer.cornerRadius = 6
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.setImage(url: related.coverURL)
        control.addSubview(cover)

        let title = UILabel(text: related.title, font: AppleUI.font(AppleUI.Typeface.cardTitle), color: AppleUI.label, lines: 2)
        let upIcon = UIImageView(image: UIImage(systemName: "person", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .regular)))
        upIcon.tintColor = AppleUI.label3
        upIcon.setContentHuggingPriority(.required, for: .horizontal)
        let up = UILabel(text: related.ownerName, font: AppleUI.font(AppleUI.Typeface.caption), color: AppleUI.label3)
        let upRow = UIStackView(arrangedSubviews: [upIcon, up])
        upRow.axis = .horizontal
        upRow.alignment = .center
        upRow.spacing = 4
        let stats = UILabel(text: "\(related.viewCount > 0 ? MobileFormat.count(related.viewCount) + "播放" : "")\(related.danmakuCount > 0 ? " · " + MobileFormat.count(related.danmakuCount) + "弹幕" : "")",
                            font: AppleUI.font(AppleUI.Typeface.meta, numeric: true), color: AppleUI.label3)
        let text = UIStackView(arrangedSubviews: [title, upRow, stats])
        text.axis = .vertical
        text.alignment = .leading
        text.spacing = 5
        text.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(text)

        let durationText = MobileFormat.durationText(related.durationText)
        let badge = PlayerPaddedLabel()
        badge.font = .monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        badge.textColor = .white
        badge.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        badge.layer.cornerRadius = 4
        badge.layer.cornerCurve = .continuous
        badge.clipsToBounds = true
        badge.insets = UIEdgeInsets(top: 1, left: 4, bottom: 1, right: 4)
        badge.text = durationText
        badge.isHidden = durationText.isEmpty
        badge.translatesAutoresizingMaskIntoConstraints = false
        cover.addSubview(badge)

        let more = UIImageView(image: UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)))
        more.tintColor = AppleUI.label3
        more.contentMode = .right
        more.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(more)

        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            cover.topAnchor.constraint(equalTo: control.topAnchor),
            cover.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            cover.widthAnchor.constraint(equalToConstant: 132),
            cover.heightAnchor.constraint(equalToConstant: 74),
            badge.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -4),
            badge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -4),
            text.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 10),
            text.topAnchor.constraint(equalTo: control.topAnchor, constant: 2),
            text.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -6),
            text.bottomAnchor.constraint(lessThanOrEqualTo: control.bottomAnchor),
            more.trailingAnchor.constraint(equalTo: control.trailingAnchor),
            more.topAnchor.constraint(equalTo: control.topAnchor, constant: 32),
            more.widthAnchor.constraint(equalToConstant: 20),
        ])
        return control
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

    private func makeCommentsSection() -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .fill
        container.spacing = 0

        if model.comments.isEmpty {
            if model.commentsError != nil {
                let box = UIView()
                box.heightAnchor.constraint(equalToConstant: 120).isActive = true
                box.addFilling(FailureStateView(onRetry: { [weak self] in
                    Task { await self?.model.reloadComments() }
                }))
                container.addArrangedSubview(box)
            } else if model.isLoadingComments {
                let spinner = UIActivityIndicatorView(style: .medium)
                spinner.startAnimating()
                let box = UIView()
                box.heightAnchor.constraint(equalToConstant: 80).isActive = true
                box.addFilling(spinner)
                container.addArrangedSubview(box)
            } else {
                let empty = UILabel(text: "还没有评论", font: AppleUI.font(AppleUI.Typeface.caption), color: AppleUI.label3, alignment: .center)
                empty.heightAnchor.constraint(equalToConstant: 96).isActive = true
                container.addArrangedSubview(empty)
            }
            return container
        }

        for comment in model.comments.prefix(20) {
            container.addArrangedSubview(makeCommentRow(comment))
        }
        return container
    }

    private func makeCommentRow(_ comment: VideoComment) -> UIView {
        let row = UIView()
        let avatar = AvatarImageView(url: comment.avatarURL, size: 32)
        row.addSubview(avatar)
        let author = UILabel(text: comment.author, font: AppleUI.font(AppleUI.Typeface.caption), color: AppleUI.label2)
        let time = UILabel(text: comment.timeText, font: AppleUI.font(AppleUI.Typeface.meta), color: AppleUI.label3)
        let message = UILabel(text: comment.message, font: AppleUI.font(AppleUI.Typeface.body), color: AppleUI.label, lines: 0)
        let like = UILabel(text: "赞 \(MobileFormat.count(comment.likeCount))", font: AppleUI.font(AppleUI.Typeface.meta, numeric: true), color: AppleUI.label3)
        let stack = UIStackView(arrangedSubviews: [author, time, message, like])
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(stack)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 20),
            avatar.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
        ])
        return row
    }

    // MARK: - 事件接线

    private func wire() {
        controls.onDismiss = { [weak self] in self?.close() }
        controls.onToggleFullscreen = { [weak self] in
            guard let self else { return }
            self.requestOrientation(self.landscape ? .portrait : .landscapeRight)
        }
        controls.onOpenShareSheet = { [weak self] in self?.openShare() }
        controls.onCast = { [weak self] in self?.openCastSheet() }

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

        if playback.isReady {
            scheduleControlsHideIfNeeded()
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

    private func openShare() {
        let activity = UIActivityViewController(activityItems: ["https://www.bilibili.com/video/\(video.bvid)"], applicationActivities: nil)
        present(activity, animated: true)
    }

    private func openCastSheet() {
        // 批 1：投屏弹层暂时用系统 AirPlay 面板入口；DLNA 弹层见 MobileCastSheet（批 2 换 UIKit）。
        model.showToast("请在更多里选择投屏设备")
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
