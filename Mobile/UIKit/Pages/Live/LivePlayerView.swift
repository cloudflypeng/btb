import AVFoundation
import UIKit

/// 直播播放器视图状态（由直播间 VC 汇总 `AppModel` + AVPlayer 状态后传入）。
struct LivePlayerViewState {
    var hasURL: Bool
    var isLoading: Bool
    var isReady: Bool
    var loadFailed: Bool
    var isPlaying: Bool
    var unavailableText: String
    var qualities: [LiveQuality]
    var selectedQN: Int?
    var coverURL: URL?
}

/// AVPlayer 画面层（`LiveSurface` 的 UIKit 版）。
final class LiveVideoSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var player: AVPlayer? {
        get { playerLayer.player }
        set { playerLayer.player = newValue }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 直播画面 + 控制层（`MobileLivePlayer` / `MobileLiveControls` 的 UIKit 版）。
/// 竖屏页与全屏横屏宿主共用一个 `AVPlayer`，各自实例化一份本视图。
final class LivePlayerView: UIView {
    let player: AVPlayer
    let isFullscreen: Bool

    var onTogglePlay: (() -> Void)?
    var onFullscreen: (() -> Void)?
    var onSelectQuality: ((Int) -> Void)?
    var onRetry: (() -> Void)?

    private let surface = LiveVideoSurfaceView()
    private let coverView = RemoteImageView()
    private let danmakuView = DanmakuDisplayView()
    private let chrome = UIView()
    private let badge = UIView()
    private let playButton = LiveIconButton(
        symbol: "pause.fill",
        pointSize: 14,
        weight: .semibold,
        visualSize: 32,
        accessibilityLabel: "暂停"
    )
    private let fullscreenButton = LiveIconButton(
        symbol: "arrow.up.left.and.arrow.down.right",
        pointSize: 13,
        weight: .semibold,
        visualSize: 32,
        accessibilityLabel: "全屏"
    )
    private let qualityHost = UIView()
    private let qualityButton = LiveMenuButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .large)
    private let failureOverlay = UIView()
    private let unavailableOverlay = UIView()
    private let unavailableLabel = UILabel()
    private var coverURL: URL?
    private var coverLoaded = false

    init(player: AVPlayer, isFullscreen: Bool) {
        self.player = player
        self.isFullscreen = isFullscreen
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .black
        clipsToBounds = true
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 构建

    private func build() {
        surface.player = player
        addFilling(surface)

        coverView.translatesAutoresizingMaskIntoConstraints = false
        coverView.placeholderIcon = nil
        coverView.backgroundColor = .clear
        coverView.clipsToBounds = true
        addFilling(coverView)

        danmakuView.translatesAutoresizingMaskIntoConstraints = false
        addFilling(danmakuView)

        buildChrome()
        addFilling(chrome)

        spinner.color = .white
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        buildFailureOverlay()
        addSubview(failureOverlay)
        NSLayoutConstraint.activate([
            failureOverlay.centerXAnchor.constraint(equalTo: centerXAnchor),
            failureOverlay.centerYAnchor.constraint(equalTo: centerYAnchor),
            failureOverlay.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 26),
            failureOverlay.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -26),
        ])

        buildUnavailableOverlay()
        addSubview(unavailableOverlay)
        NSLayoutConstraint.activate([
            unavailableOverlay.centerXAnchor.constraint(equalTo: centerXAnchor),
            unavailableOverlay.centerYAnchor.constraint(equalTo: centerYAnchor),
            unavailableOverlay.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 26),
            unavailableOverlay.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -26),
        ])
    }

    private func buildChrome() {
        chrome.translatesAutoresizingMaskIntoConstraints = false

        let gradient = LiveGradientView(
            colors: [.clear, UIColor.black.withAlphaComponent(0.55)],
            start: CGPoint(x: 0.5, y: 0.5),
            end: CGPoint(x: 0.5, y: 1)
        )
        chrome.addSubview(gradient)

        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.backgroundColor = UIColor(hex: 0xFF3B5C)
        badge.layer.cornerRadius = 11
        badge.isUserInteractionEnabled = false
        let dot = UIView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.backgroundColor = .white
        dot.layer.cornerRadius = 2
        let liveLabel = UILabel(text: "直播", font: .systemFont(ofSize: 10, weight: .bold), color: .white)
        badge.addSubview(dot)
        badge.addSubview(liveLabel)
        NSLayoutConstraint.activate([
            dot.leadingAnchor.constraint(equalTo: badge.leadingAnchor, constant: 8),
            dot.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 4),
            dot.heightAnchor.constraint(equalToConstant: 4),
            liveLabel.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 4),
            liveLabel.trailingAnchor.constraint(equalTo: badge.trailingAnchor, constant: -8),
            liveLabel.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            badge.heightAnchor.constraint(equalToConstant: 22),
            badge.topAnchor.constraint(equalTo: chrome.topAnchor, constant: 10),
            badge.leadingAnchor.constraint(equalTo: chrome.leadingAnchor, constant: 12),
        ])
        chrome.addSubview(badge)

        playButton.onTap = { [weak self] in self?.onTogglePlay?() }

        fullscreenButton.onTap = { [weak self] in self?.onFullscreen?() }

        qualityButton.translatesAutoresizingMaskIntoConstraints = false
        var config = UIButton.Configuration.plain()
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 9, bottom: 0, trailing: 9)
        config.background.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        config.background.cornerRadius = 13
        config.baseForegroundColor = .white
        config.title = "清晰度"
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 10.5, weight: .semibold)
            return outgoing
        }
        qualityButton.configuration = config
        qualityButton.showsMenuAsPrimaryAction = true
        qualityButton.accessibilityLabel = "清晰度"
        qualityHost.translatesAutoresizingMaskIntoConstraints = false
        qualityHost.addSubview(qualityButton)
        NSLayoutConstraint.activate([
            qualityButton.centerXAnchor.constraint(equalTo: qualityHost.centerXAnchor),
            qualityButton.centerYAnchor.constraint(equalTo: qualityHost.centerYAnchor),
            qualityButton.heightAnchor.constraint(equalToConstant: 26),
            qualityHost.widthAnchor.constraint(equalTo: qualityButton.widthAnchor),
            qualityHost.heightAnchor.constraint(equalToConstant: 44),
        ])

        let row = UIStackView(arrangedSubviews: [playButton, UIView(), qualityHost, fullscreenButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        chrome.addSubview(row)

        NSLayoutConstraint.activate([
            gradient.leadingAnchor.constraint(equalTo: chrome.leadingAnchor),
            gradient.trailingAnchor.constraint(equalTo: chrome.trailingAnchor),
            gradient.bottomAnchor.constraint(equalTo: chrome.bottomAnchor),
            gradient.heightAnchor.constraint(equalToConstant: 90),

            row.leadingAnchor.constraint(equalTo: chrome.leadingAnchor, constant: 6),
            row.trailingAnchor.constraint(equalTo: chrome.trailingAnchor, constant: -6),
            row.bottomAnchor.constraint(equalTo: chrome.bottomAnchor, constant: -(isFullscreen ? 16 : 4)),
            row.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    private func buildFailureOverlay() {
        failureOverlay.translatesAutoresizingMaskIntoConstraints = false
        failureOverlay.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        failureOverlay.layer.cornerRadius = 12
        failureOverlay.layer.cornerCurve = .continuous

        let icon = UIImageView(image: UIImage(
            systemName: "exclamationmark.triangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .light)
        ))
        icon.tintColor = .systemOrange
        icon.contentMode = .scaleAspectFit
        let title = UILabel(
            text: "直播流播放失败",
            font: .systemFont(ofSize: 12, weight: .semibold),
            color: .white
        )
        let retry = LiveTextButton(
            title: "重试",
            font: .systemFont(ofSize: 11.5, weight: .semibold),
            titleColor: .white,
            background: UIColor.white.withAlphaComponent(0.18),
            visualHeight: 28,
            horizontalPadding: 14,
            accessibilityLabel: "重试"
        )
        retry.onTap = { [weak self] in self?.onRetry?() }

        let stack = UIStackView(arrangedSubviews: [icon, title, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        failureOverlay.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: failureOverlay.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: failureOverlay.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: failureOverlay.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: failureOverlay.trailingAnchor, constant: -18),
        ])
    }

    private func buildUnavailableOverlay() {
        unavailableOverlay.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "tv.slash",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .light)
        ))
        icon.tintColor = UIColor.white.withAlphaComponent(0.55)
        icon.contentMode = .scaleAspectFit

        unavailableLabel.font = .systemFont(ofSize: 12)
        unavailableLabel.textColor = UIColor.white.withAlphaComponent(0.75)
        unavailableLabel.numberOfLines = 0
        unavailableLabel.textAlignment = .center
        unavailableLabel.translatesAutoresizingMaskIntoConstraints = false
        unavailableLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 300).isActive = true

        let retry = LiveTextButton(
            title: "重试",
            font: .systemFont(ofSize: 11.5, weight: .semibold),
            titleColor: .white,
            background: UIColor.white.withAlphaComponent(0.18),
            visualHeight: 28,
            horizontalPadding: 14,
            accessibilityLabel: "重试"
        )
        retry.onTap = { [weak self] in self?.onRetry?() }

        let stack = UIStackView(arrangedSubviews: [icon, unavailableLabel, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        unavailableOverlay.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: unavailableOverlay.topAnchor),
            stack.bottomAnchor.constraint(equalTo: unavailableOverlay.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: unavailableOverlay.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: unavailableOverlay.trailingAnchor),
        ])
    }

    // MARK: 刷新

    func apply(_ state: LivePlayerViewState) {
        if !coverLoaded || state.coverURL != coverURL {
            coverLoaded = true
            coverURL = state.coverURL
            coverView.setImage(url: state.coverURL)
        }
        let showCover = state.hasURL && !state.isReady && !state.loadFailed
        coverView.isHidden = !showCover
        coverView.alpha = 0.4
        surface.alpha = state.isReady ? 1 : 0
        chrome.isHidden = !state.hasURL

        let showSpinner = (state.hasURL && !state.isReady && !state.loadFailed) || (!state.hasURL && state.isLoading)
        spinner.isHidden = !showSpinner
        if showSpinner {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }

        failureOverlay.isHidden = !(state.hasURL && state.loadFailed)
        unavailableOverlay.isHidden = !(!state.hasURL && !state.isLoading)
        unavailableLabel.text = state.unavailableText

        playButton.setSymbol(state.isPlaying ? "pause.fill" : "play.fill", pointSize: 14, weight: .semibold)
        playButton.accessibilityLabel = state.isPlaying ? "暂停" : "播放"
        fullscreenButton.setSymbol(
            isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
            pointSize: 13,
            weight: .semibold
        )
        fullscreenButton.accessibilityLabel = isFullscreen ? "退出全屏" : "全屏"

        qualityHost.isHidden = state.qualities.isEmpty
        let qualityTitle = state.qualities.first(where: { $0.qn == state.selectedQN })?.desc ?? "清晰度"
        if qualityButton.configuration?.title != qualityTitle {
            qualityButton.configuration?.title = qualityTitle
        }
        let actions = state.qualities.map { quality in
            UIAction(title: quality.desc, state: quality.qn == state.selectedQN ? .on : .off) { [weak self] _ in
                self?.onSelectQuality?(quality.qn)
            }
        }
        qualityButton.menu = UIMenu(children: actions)
    }

    func applyDanmaku(items: [DanmakuItem], isPlaying: Bool) {
        danmakuView.apply(
            player: player,
            items: items,
            isPlaying: isPlaying,
            opacity: 0.92,
            speed: 1.0,
            fontScale: 1.0
        )
    }

    func stopDanmaku() {
        danmakuView.stop()
    }

    /// 全屏视图退场时断开图层，避免和竖屏层同时挂着。
    func detachSurface() {
        surface.player = nil
    }
}
