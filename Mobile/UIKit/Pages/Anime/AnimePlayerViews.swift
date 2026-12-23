import AVKit
import UIKit

// MARK: - 圆形图标按钮

/// 32×32 圆形深色半透明图标钮（播放 / 暂停 / 全屏）。
final class AnimeCircularButton: ActionControl {
    private let imageView = UIImageView()

    init(symbol: String, pointSize: CGFloat, onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: false, onTap: onTap)
        backgroundColor = UIColor.black.withAlphaComponent(0.35)
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        imageView.tintColor = .white
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = false
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 32),
            heightAnchor.constraint(equalToConstant: 32),
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setSymbol(symbol, pointSize: pointSize)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSymbol(_ name: String, pointSize: CGFloat) {
        imageView.image = UIImage(
            systemName: name,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        )
    }
}

// MARK: - 播放控制条

/// 番剧播放控制层（`MobileAnimeControls`）：底部渐变（高 90，透明 → 黑 55%）+
/// 左播放/暂停、右清晰度菜单（UIMenu 勾选当前 qn）与全屏切换。
final class AnimePlayerControlsView: UIView {
    var onTogglePlay: (() -> Void)?
    var onSelectQuality: ((Int) -> Void)?
    var onFullscreen: (() -> Void)?

    private let isFullscreen: Bool
    private let gradient = CAGradientLayer()
    private let playButton: AnimeCircularButton
    private let qualityButton = UIButton(type: .system)
    private let fullscreenButton: AnimeCircularButton
    private let bottomRow = UIStackView()

    init(player: AVPlayer, isFullscreen: Bool) {
        self.isFullscreen = isFullscreen
        let play = AnimeCircularButton(symbol: "play.fill", pointSize: 14) {}
        self.playButton = play
        let full = AnimeCircularButton(
            symbol: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
            pointSize: 13
        ) {}
        self.fullscreenButton = full
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        gradient.colors = [
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.55).cgColor,
        ]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(gradient, at: 0)

        playButton.onTap = { [weak self] in self?.onTogglePlay?() }
        fullscreenButton.onTap = { [weak self] in self?.onFullscreen?() }
        playButton.isAccessibilityElement = true
        playButton.accessibilityTraits = .button
        fullscreenButton.isAccessibilityElement = true
        fullscreenButton.accessibilityLabel = isFullscreen ? "退出全屏" : "全屏"
        fullscreenButton.accessibilityTraits = .button

        qualityButton.translatesAutoresizingMaskIntoConstraints = false
        qualityButton.showsMenuAsPrimaryAction = true
        qualityButton.accessibilityLabel = "清晰度"
        qualityButton.isHidden = true

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        bottomRow.axis = .horizontal
        bottomRow.alignment = .center
        bottomRow.spacing = 14
        bottomRow.translatesAutoresizingMaskIntoConstraints = false
        bottomRow.addArrangedSubview(playButton)
        bottomRow.addArrangedSubview(spacer)
        bottomRow.addArrangedSubview(qualityButton)
        bottomRow.addArrangedSubview(fullscreenButton)
        addSubview(bottomRow)

        NSLayoutConstraint.activate([
            bottomRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            bottomRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            bottomRow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: isFullscreen ? -22 : -10),
            bottomRow.heightAnchor.constraint(equalToConstant: 32),
            qualityButton.heightAnchor.constraint(equalToConstant: 26),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = CGRect(x: 0, y: bounds.height - 90, width: bounds.width, height: 90)
        CATransaction.commit()
    }

    func update(isPlaying: Bool, qualities: [AnimeQuality], selectedQN: Int?) {
        let symbol = isPlaying ? "pause.fill" : "play.fill"
        playButton.setSymbol(symbol, pointSize: 14)
        playButton.accessibilityLabel = isPlaying ? "暂停" : "播放"

        guard !qualities.isEmpty else {
            qualityButton.isHidden = true
            return
        }
        qualityButton.isHidden = false
        let selectedLabel = qualities.first(where: { $0.qn == selectedQN })?.label ?? "清晰度"
        var config = UIButton.Configuration.plain()
        config.title = selectedLabel
        config.baseForegroundColor = .white
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 9, bottom: 0, trailing: 9)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = AnimeStyle.font(10.5, .semibold)
            return out
        }
        config.background.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        config.background.cornerRadius = 13
        qualityButton.configuration = config

        qualityButton.menu = UIMenu(children: qualities.map { quality in
            UIAction(
                title: quality.label,
                state: quality.qn == selectedQN ? .on : .off
            ) { [weak self] _ in
                self?.onSelectQuality?(quality.qn)
            }
        })
    }
}

// MARK: - 播放画面

/// 番剧播放面板（`MobileAnimePlayerPane`）：AVPlayer + VideoSurfaceView，
/// 覆盖层（未播放时封面 35% + 转圈 / 加载中 / 不可播放 / 播放失败重试），
/// 控制条，核心重启后自动重取一次，剧集播完回调下一集。
final class AnimePlayerPaneView: UIView {
    let player: AVPlayer

    var onRetry: (() -> Void)?
    var onEpisodeEnded: (() -> Void)?
    var onRecoverCore: (() -> Void)?
    var onOpenFullscreen: (() -> Void)?
    var onSelectQuality: ((Int) -> Void)?
    var onServiceRecovered: (() -> Void)?

    private let surface = VideoSurfaceView()
    private let cover = RemoteImageView()
    private let coverSpinner = UIActivityIndicatorView(style: .medium)
    private let loadingStack = UIStackView()
    private let loadingSpinner = UIActivityIndicatorView(style: .medium)
    private let unavailableView = UIView()
    private let unavailableLabel = UILabel()
    private let failureOverlay = UIView()
    private let controls: AnimePlayerControlsView
    private weak var fullscreenControls: AnimePlayerControlsView?
    private weak var fullscreenSurface: VideoSurfaceView?

    private(set) var isPlaying = false
    private(set) var isReady = false
    private(set) var loadFailed = false
    private var didRecoverCore = false
    private var statusObservation: NSKeyValueObservation?
    private var currentURL: URL?

    private var hasPlayback = false
    private var lastIsLoading = false
    private var lastErrorText: String?
    private var lastQualities: [AnimeQuality] = []
    private var lastSelectedQN: Int?

    override class var layerClass: AnyClass { CALayer.self }

    init(player: AVPlayer) {
        self.player = player
        self.controls = AnimePlayerControlsView(player: player, isFullscreen: false)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .black
        clipsToBounds = true

        surface.player = player
        surface.alpha = 0
        addFilling(surface)

        cover.placeholderIcon = "play.rectangle"
        cover.alpha = 0.35
        cover.isHidden = true
        cover.isUserInteractionEnabled = false
        addFilling(cover)

        coverSpinner.translatesAutoresizingMaskIntoConstraints = false
        coverSpinner.color = .white
        coverSpinner.hidesWhenStopped = true
        coverSpinner.isHidden = true
        addSubview(coverSpinner)

        loadingSpinner.translatesAutoresizingMaskIntoConstraints = false
        loadingSpinner.color = .white
        let loadingLabel = AnimeStyle.label("正在加载剧集…", 11.5, color: UIColor.white.withAlphaComponent(0.75))
        loadingStack.axis = .vertical
        loadingStack.alignment = .center
        loadingStack.spacing = 9
        loadingStack.translatesAutoresizingMaskIntoConstraints = false
        loadingStack.isHidden = true
        loadingStack.addArrangedSubview(loadingSpinner)
        loadingStack.addArrangedSubview(loadingLabel)
        addSubview(loadingStack)

        buildUnavailableView()
        buildFailureOverlay()

        controls.onTogglePlay = { [weak self] in self?.togglePlay() }
        controls.onSelectQuality = { [weak self] qn in self?.onSelectQuality?(qn) }
        controls.onFullscreen = { [weak self] in self?.onOpenFullscreen?() }
        controls.isHidden = true
        addFilling(controls)

        NSLayoutConstraint.activate([
            coverSpinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            coverSpinner.centerYAnchor.constraint(equalTo: centerYAnchor),
            loadingStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            loadingStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleItemDidEnd(_:)),
            name: .AVPlayerItemDidPlayToEndTime,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleCoreRecovered),
            name: .btbCoreRecovered,
            object: nil
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
        statusObservation?.invalidate()
    }

    private func buildUnavailableView() {
        unavailableView.translatesAutoresizingMaskIntoConstraints = false
        unavailableView.isHidden = true

        let icon = UIImageView(image: AnimeStyle.symbol("play.slash", size: 25, weight: .light))
        icon.tintColor = UIColor.white.withAlphaComponent(0.55)
        icon.contentMode = .scaleAspectFit

        unavailableLabel.font = AnimeStyle.font(12)
        unavailableLabel.textColor = UIColor.white.withAlphaComponent(0.78)
        unavailableLabel.numberOfLines = 0
        unavailableLabel.textAlignment = .center
        unavailableLabel.translatesAutoresizingMaskIntoConstraints = false

        let retry = makeRetryButton()
        let stack = UIStackView(arrangedSubviews: [icon, unavailableLabel, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        unavailableView.addSubview(stack)
        addSubview(unavailableView)

        NSLayoutConstraint.activate([
            unavailableView.topAnchor.constraint(equalTo: topAnchor),
            unavailableView.leadingAnchor.constraint(equalTo: leadingAnchor),
            unavailableView.trailingAnchor.constraint(equalTo: trailingAnchor),
            unavailableView.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: unavailableView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: unavailableView.centerYAnchor),
            unavailableLabel.widthAnchor.constraint(lessThanOrEqualTo: unavailableView.widthAnchor, constant: -52),
        ])
    }

    private func buildFailureOverlay() {
        failureOverlay.translatesAutoresizingMaskIntoConstraints = false
        failureOverlay.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        failureOverlay.layer.cornerRadius = 12
        failureOverlay.layer.cornerCurve = .continuous
        failureOverlay.isHidden = true

        let icon = UIImageView(image: AnimeStyle.symbol("exclamationmark.triangle", size: 23, weight: .light))
        icon.tintColor = .orange
        icon.contentMode = .scaleAspectFit
        let title = AnimeStyle.label("剧集播放失败", 12, .semibold, color: .white)
        let retry = makeRetryButton()

        let stack = UIStackView(arrangedSubviews: [icon, title, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        failureOverlay.addSubview(stack)
        addSubview(failureOverlay)

        NSLayoutConstraint.activate([
            failureOverlay.centerXAnchor.constraint(equalTo: centerXAnchor),
            failureOverlay.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.topAnchor.constraint(equalTo: failureOverlay.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: failureOverlay.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: failureOverlay.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: failureOverlay.trailingAnchor, constant: -18),
        ])
    }

    private func makeRetryButton() -> ActionControl {
        let button = ActionControl(pressScale: 0.96, haptic: false) { [weak self] in
            self?.onRetry?()
        }
        button.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        button.layer.cornerRadius = 14
        button.layer.cornerCurve = .continuous
        let label = AnimeStyle.label("重试", 11.5, .semibold, color: .white)
        label.isUserInteractionEnabled = false
        button.addFilling(label, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
        button.isAccessibilityElement = true
        button.accessibilityLabel = "重试"
        button.accessibilityTraits = .button
        return button
    }

    // MARK: - 状态更新

    /// 由播放页在模型变化时调用。
    func update(
        playbackURL: URL?,
        isLoading: Bool,
        errorText: String?,
        episodeCoverURL: URL?,
        qualities: [AnimeQuality],
        selectedQN: Int?
    ) {
        lastIsLoading = isLoading
        lastErrorText = errorText
        lastQualities = qualities
        lastSelectedQN = selectedQN
        cover.setImage(url: episodeCoverURL)
        hasPlayback = playbackURL != nil
        applyPlayback(url: playbackURL)
        applyVisibility()
    }

    private func applyPlayback(url: URL?) {
        let currentAssetURL = (player.currentItem?.asset as? AVURLAsset)?.url
        let changed = url != currentURL || currentAssetURL != url
        guard changed else { return }

        statusObservation?.invalidate()
        statusObservation = nil
        loadFailed = false
        isReady = false

        guard let url else {
            currentURL = nil
            player.pause()
            setPlaying(false)
            return
        }

        didRecoverCore = false
        currentURL = url
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self, weak item] observed, _ in
            DispatchQueue.main.async {
                guard let self, let item, item === self.player.currentItem else { return }
                switch observed.status {
                case .readyToPlay:
                    guard !self.isReady else { return }
                    self.isReady = true
                    self.applyVisibility()
                case .failed:
                    guard !self.loadFailed else { return }
                    self.loadFailed = true
                    self.setPlaying(false)
                    self.applyVisibility()
                    self.recoverCoreAndRetry()
                default:
                    break
                }
            }
        }

        activateFocus()
        player.play()
        setPlaying(true)
    }

    private func recoverCoreAndRetry() {
        guard !didRecoverCore else { return }
        didRecoverCore = true
        onRecoverCore?()
    }

    private func applyVisibility() {
        surface.alpha = isReady ? 1 : 0
        fullscreenSurface?.alpha = isReady ? 1 : 0
        if hasPlayback {
            surface.isHidden = false
            controls.isHidden = false
            let showCover = !isReady && !loadFailed
            cover.isHidden = !showCover
            if showCover {
                coverSpinner.isHidden = false
                coverSpinner.startAnimating()
            } else {
                coverSpinner.stopAnimating()
                coverSpinner.isHidden = true
            }
            failureOverlay.isHidden = !loadFailed
            unavailableView.isHidden = true
            loadingStack.isHidden = true
            loadingSpinner.stopAnimating()
        } else {
            surface.isHidden = true
            controls.isHidden = true
            cover.isHidden = true
            coverSpinner.stopAnimating()
            coverSpinner.isHidden = true
            failureOverlay.isHidden = true
            if lastIsLoading {
                loadingStack.isHidden = false
                loadingSpinner.startAnimating()
                unavailableView.isHidden = true
            } else {
                loadingStack.isHidden = true
                loadingSpinner.stopAnimating()
                unavailableView.isHidden = false
                unavailableLabel.text = lastErrorText ?? "剧集暂不可播放"
            }
        }
        refreshControls()
    }

    private func refreshControls() {
        controls.update(isPlaying: isPlaying, qualities: lastQualities, selectedQN: lastSelectedQN)
        fullscreenControls?.update(isPlaying: isPlaying, qualities: lastQualities, selectedQN: lastSelectedQN)
    }

    private func setPlaying(_ value: Bool) {
        guard isPlaying != value else { return }
        isPlaying = value
        refreshControls()
    }

    private func activateFocus() {
        MobilePlaybackFocus.shared.activate(
            player,
            pause: { [weak self] in
                guard let self else { return false }
                guard self.player.timeControlStatus != .paused else { return false }
                self.player.pause()
                self.setPlaying(false)
                return true
            },
            resume: { [weak self] in
                guard let self else { return }
                self.player.play()
                self.setPlaying(true)
            }
        )
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
            setPlaying(false)
        } else {
            activateFocus()
            player.play()
            setPlaying(true)
        }
    }

    func attachFullscreenControls(_ controls: AnimePlayerControlsView?) {
        fullscreenControls = controls
        refreshControls()
    }

    func attachFullscreenSurface(_ view: VideoSurfaceView?) {
        fullscreenSurface = view
        view?.alpha = isReady ? 1 : 0
    }

    func teardown() {
        player.pause()
        MobilePlaybackFocus.shared.deactivate(player)
        setPlaying(false)
    }

    @objc private func handleItemDidEnd(_ note: Notification) {
        guard let item = note.object as? AVPlayerItem, item === player.currentItem else { return }
        onEpisodeEnded?()
    }

    @objc private func handleCoreRecovered() {
        onServiceRecovered?()
    }
}

// MARK: - 横屏全屏画布

/// 全屏横屏画布：黑底 + 同一 AVPlayer 的画面 + 全屏控制条（退出全屏）。
final class AnimePlayerFullscreenCanvasView: UIView {
    private let onExit: () -> Void
    private let surface = VideoSurfaceView()
    private let controls: AnimePlayerControlsView

    init(pane: AnimePlayerPaneView, onExit: @escaping () -> Void) {
        self.onExit = onExit
        self.controls = AnimePlayerControlsView(player: pane.player, isFullscreen: true)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .black

        surface.player = pane.player
        addFilling(surface)
        pane.attachFullscreenSurface(surface)

        controls.onTogglePlay = { [weak pane] in pane?.togglePlay() }
        controls.onSelectQuality = { [weak pane] qn in pane?.onSelectQuality?(qn) }
        controls.onFullscreen = { [weak self] in self?.onExit() }
        addFilling(controls)
        pane.attachFullscreenControls(controls)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
