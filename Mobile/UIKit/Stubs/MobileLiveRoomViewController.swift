import AVFoundation
import UIKit

/// 直播间页（`MobileLiveRoomView` 的 UIKit 版）：
/// 原生导航栏（空标题 + 系统返回）→ 16:9 直播画面（AVPlayer + 弹幕层 + 播放/清晰度/全屏控制）
/// → 主播信息栏 → 分隔线 → 聊天流 → 底部弹幕输入栏。
final class MobileLiveRoomViewController: UIViewController {
    private let room: LiveRoom
    private var model: AppModel { MobileUIShell.shared.model }

    // 播放
    private let player = AVPlayer()
    private var statusObservation: NSKeyValueObservation?
    private var currentPlaybackURL: URL?
    private var isPlaying = false
    private var isReady = false
    private var loadFailed = false
    private var didRecoverCore = false

    // 全屏
    private var fullscreenPlayer: LivePlayerView?
    private var fullscreenHost: LandscapePlayerHostController?
    private var isPresentingFullscreen = false

    // 弹幕
    private var danmakuItems: [DanmakuItem] = []
    private var danmakuSeen = Set<String>()
    private var danmakuLastTime: Double = 0
    private var danmakuLane = 0

    // 视图
    private var portraitPlayer: LivePlayerView!
    private var infoBar: LiveRoomInfoBarView!
    private let chatList = LiveChatListView()
    private var composer: LiveComposerView!

    init(room: LiveRoom) {
        self.room = room
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never

        buildLayout()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(coreRecovered),
            name: .btbCoreRecovered,
            object: nil
        )
        armModel()
        applyModel()
        applyPlaybackIfNeeded()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if model.activeLiveRoom?.roomID != room.roomID {
            model.openLiveRoom(room)
        }
        updatePlayerViews()
        updateDanmaku()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard !isPresentingFullscreen else { return }
        closeRoom()
    }

    private func closeRoom() {
        player.pause()
        isPlaying = false
        statusObservation = nil
        MobilePlaybackFocus.shared.deactivate(player)
        portraitPlayer?.stopDanmaku()
        fullscreenPlayer?.stopDanmaku()
        model.closeLiveRoom()
    }

    // MARK: 构建

    private func buildLayout() {
        let playerContainer = UIView()
        playerContainer.translatesAutoresizingMaskIntoConstraints = false
        playerContainer.backgroundColor = .black
        playerContainer.clipsToBounds = true
        view.addSubview(playerContainer)

        let pv = LivePlayerView(player: player, isFullscreen: false)
        pv.onTogglePlay = { [weak self] in self?.togglePlay() }
        pv.onFullscreen = { [weak self] in self?.enterFullscreen() }
        pv.onSelectQuality = { [weak self] qn in
            Task { [weak self] in await self?.model.selectLiveQuality(qn) }
        }
        pv.onRetry = { [weak self] in self?.retryPlayback() }
        playerContainer.addFilling(pv)
        portraitPlayer = pv

        let info = LiveRoomInfoBarView(room: room)
        info.onShare = { [weak self] url in self?.presentShare(url) }
        info.onFollow = { [weak self] in
            Task { [weak self] in await self?.model.toggleLiveFollow() }
        }
        info.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(info)
        infoBar = info

        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = AppThemeUI.divider
        view.addSubview(divider)

        view.addSubview(chatList)

        composer = LiveComposerView(model: model)
        view.addSubview(composer)

        NSLayoutConstraint.activate([
            playerContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            playerContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            playerContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            playerContainer.heightAnchor.constraint(equalTo: playerContainer.widthAnchor, multiplier: 9.0 / 16.0),

            info.topAnchor.constraint(equalTo: playerContainer.bottomAnchor),
            info.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            info.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            divider.topAnchor.constraint(equalTo: info.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),

            chatList.topAnchor.constraint(equalTo: divider.bottomAnchor),
            chatList.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chatList.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            chatList.bottomAnchor.constraint(equalTo: composer.topAnchor),

            composer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            composer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            composer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.activeLiveRoom?.roomID
            _ = self.model.liveRoomInfo
            _ = self.model.livePlayback
            _ = self.model.livePlayError
            _ = self.model.isLoadingLivePlay
            _ = self.model.liveQualities
            _ = self.model.liveSelectedQN
            _ = self.model.liveChatMessages
            _ = self.model.liveConnected
            _ = self.model.livePopularity
            _ = self.model.liveWatched
            _ = self.model.liveIsFollowing
            _ = self.model.hasAccount
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        applyInfoBar()
        chatList.apply(messages: model.liveChatMessages, connected: model.liveConnected)
        applyPlaybackIfNeeded()
        updatePlayerViews()
        updateDanmaku()
    }

    private var info: LiveRoomInfo? {
        model.activeLiveRoom?.roomID == room.roomID ? model.liveRoomInfo : nil
    }

    private func applyInfoBar() {
        let anchorNameRaw = info?.anchorName ?? room.anchorName
        let anchorName = anchorNameRaw.isEmpty ? "未知主播" : anchorNameRaw
        let titleRaw = info?.title ?? room.title
        let title = titleRaw.isEmpty ? "直播间" : titleRaw

        let areaRaw = info?.areaName ?? room.areaName
        var areaText = ""
        if !areaRaw.isEmpty {
            if let parent = info?.parentAreaName, !parent.isEmpty, parent != areaRaw {
                areaText = "\(parent) · \(areaRaw)"
            } else {
                areaText = areaRaw
            }
        }

        let online = model.livePopularity > 0 ? model.livePopularity : (info?.online ?? 0)
        let watched = model.liveWatched > 0 ? model.liveWatched : (info?.watched ?? 0)
        let avatarURL = info?.avatarURL ?? room.avatarURL
        let shareURL = info?.pageURL ?? room.pageURL

        infoBar.update(
            title: title,
            areaText: areaText,
            online: online,
            watched: watched,
            anchorName: anchorName,
            avatarURL: avatarURL,
            isFollowing: model.liveIsFollowing,
            shareURL: shareURL
        )
    }

    // MARK: 播放

    private var playbackURL: URL? {
        guard model.livePlayback?.playable == true else { return nil }
        return model.livePlayback?.playbackURL
    }

    private func applyPlaybackIfNeeded() {
        let url = playbackURL
        guard url != currentPlaybackURL else { return }
        applyPlayback(url: url)
    }

    /// 重试：重新要一次流；若地址没变但上一条 item 已经失败，强制重建 item。
    private func retryPlayback() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.refreshLivePlayback()
            self.forceReapplyIfFailed()
        }
    }

    private func forceReapplyIfFailed() {
        let url = playbackURL
        if loadFailed, url != nil {
            applyPlayback(url: url)
        } else if url != currentPlaybackURL {
            applyPlayback(url: url)
        }
    }

    private func applyPlayback(url: URL?) {
        let wasFailed = loadFailed
        currentPlaybackURL = url
        statusObservation = nil
        loadFailed = false

        guard let url else {
            isReady = false
            player.pause()
            isPlaying = false
            updatePlayerViews()
            return
        }

        if wasFailed || (player.currentItem?.asset as? AVURLAsset)?.url != url {
            isReady = false
            didRecoverCore = false
            let item = AVPlayerItem(url: url)
            player.replaceCurrentItem(with: item)
            statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.player.currentItem === item else { return }
                    switch item.status {
                    case .readyToPlay:
                        self.isReady = true
                        self.updatePlayerViews()
                        self.updateDanmaku()
                    case .failed:
                        self.loadFailed = true
                        self.isPlaying = false
                        self.updatePlayerViews()
                        self.recoverCoreAndRetry()
                    default:
                        break
                    }
                }
            }
        }
        activateFocus()
        player.play()
        isPlaying = true
        updatePlayerViews()
    }

    private func activateFocus() {
        MobilePlaybackFocus.shared.activate(
            player,
            pause: { [weak self] in
                guard let self else { return false }
                guard self.player.timeControlStatus != .paused else { return false }
                self.player.pause()
                self.isPlaying = false
                self.updatePlayerViews()
                return true
            },
            resume: { [weak self] in
                self?.player.play()
                self?.isPlaying = true
                self?.updatePlayerViews()
                self?.updateDanmaku()
            }
        )
    }

    private func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            activateFocus()
            player.play()
            isPlaying = true
        }
        updatePlayerViews()
        updateDanmaku()
    }

    /// 直播流走核心自己的网关；加载失败可能是 bbcore 掉了：每个房间只重启核心重试一次。
    private func recoverCoreAndRetry() {
        guard !didRecoverCore else { return }
        didRecoverCore = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard await self.model.recoverCore(reason: "live") else { return }
            await self.model.refreshLivePlayback()
            self.forceReapplyIfFailed()
        }
    }

    @objc private func coreRecovered() {
        Task { [weak self] in
            await self?.model.refreshLivePlayback()
        }
    }

    private func updatePlayerViews() {
        let hasURL = playbackURL != nil
        let state = LivePlayerViewState(
            hasURL: hasURL,
            isLoading: model.isLoadingLivePlay,
            isReady: isReady,
            loadFailed: loadFailed,
            isPlaying: isPlaying,
            unavailableText: model.livePlayError ?? model.livePlayback?.unavailableText ?? "直播暂不可播放",
            qualities: model.liveQualities,
            selectedQN: model.liveSelectedQN,
            coverURL: model.liveRoomInfo?.coverURL ?? room.coverURL
        )
        portraitPlayer?.apply(state)
        fullscreenPlayer?.apply(state)
    }

    // MARK: 弹幕层

    private func updateDanmaku() {
        let hasURL = playbackURL != nil
        let rawTime = player.currentTime().seconds
        let time = rawTime.isFinite ? max(0, rawTime) : 0

        if time + 0.5 < danmakuLastTime {
            // 切清晰度 / 重新拉流后时间轴归零：清空旧弹幕。
            danmakuItems.removeAll()
            danmakuSeen.removeAll()
            danmakuLastTime = 0
            danmakuLane = 0
        }
        if !hasURL {
            danmakuItems.removeAll()
            danmakuSeen.removeAll()
            danmakuLastTime = 0
            danmakuLane = 0
        } else if isReady {
            for message in model.liveChatMessages where message.kind == .danmaku {
                guard !danmakuSeen.contains(message.id) else { continue }
                danmakuSeen.insert(message.id)
                let start = max(time, danmakuLastTime)
                danmakuLastTime = start
                var item = DanmakuItem(
                    id: message.id,
                    start: start,
                    mode: 1,
                    text: message.text,
                    colorValue: message.color ?? 0xFFFFFF,
                    fontSize: 25
                )
                item.lane = danmakuLane
                danmakuLane = (danmakuLane + 1) % 5
                danmakuItems.append(item)
            }
            if danmakuItems.count > 120 {
                danmakuItems.removeFirst(danmakuItems.count - 120)
            }
        }

        let playing = hasURL && isReady && isPlaying
        portraitPlayer?.applyDanmaku(items: danmakuItems, isPlaying: playing)
        fullscreenPlayer?.applyDanmaku(items: danmakuItems, isPlaying: playing)
    }

    // MARK: 全屏

    private func enterFullscreen() {
        guard fullscreenHost == nil else { return }
        guard let top = UIApplication.shared.topViewController() else { return }

        let fs = LivePlayerView(player: player, isFullscreen: true)
        fs.onTogglePlay = { [weak self] in self?.togglePlay() }
        fs.onFullscreen = { [weak self] in self?.exitFullscreen() }
        fs.onSelectQuality = { [weak self] qn in
            Task { [weak self] in await self?.model.selectLiveQuality(qn) }
        }
        fs.onRetry = { [weak self] in self?.retryPlayback() }
        fullscreenPlayer = fs
        updatePlayerViews()
        updateDanmaku()

        let host = LandscapePlayerHostController(content: fs)
        host.modalTransitionStyle = .crossDissolve
        fullscreenHost = host
        isPresentingFullscreen = true
        top.present(host, animated: false) {
            requestVideoOrientation(.landscapeRight)
        }
    }

    private func exitFullscreen() {
        guard let host = fullscreenHost else { return }
        fullscreenHost = nil
        isPresentingFullscreen = false
        let fs = fullscreenPlayer
        fullscreenPlayer = nil
        fs?.stopDanmaku()
        fs?.detachSurface()
        host.dismiss(animated: false) { [weak self] in
            requestVideoOrientation(.portrait)
            self?.updatePlayerViews()
            self?.updateDanmaku()
        }
    }

    // MARK: 分享

    private func presentShare(_ url: URL) {
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        present(sheet, animated: true)
    }
}
