import AVKit
import UIKit

/// 播放页控制层（UIKit 版，对应 `PlayerNativeControls`）。
///
/// 版面：顶栏（返回 / 投屏 / 更多）→ 中央暂停三角（只在暂停时显示）→ 底部
/// （进度条 + 时间，播放键 / 倍速 / 清晰度 / 全屏）。深色材质 + 上下渐变遮罩
/// （顶 64 / 底 120，强度按画面最亮处 35% / 15% 自适应）。
@MainActor
final class PlayerControlsView: UIView {

    let playback: MobilePlaybackController

    var onDismiss: (() -> Void)?
    var onToggleFullscreen: (() -> Void)?
    var onOpenShareSheet: (() -> Void)?
    var onCast: (() -> Void)?
    /// 顶栏「⋯」：系统 action sheet（更多）。
    var onMore: (() -> Void)?
    /// 系统投屏控件被按下（先暂停播放）。
    var onRoutePickerTouch: (() -> Void)?

    /// 控件层顶部让开状态栏的高度（竖屏画面顶到屏幕顶时用）。
    var topSafeInset: CGFloat = 0 {
        didSet { topBarTopConstraint?.constant = topSafeInset + 2 }
    }
    private var topBarTopConstraint: NSLayoutConstraint?

    var isFullscreen = false {
        didSet {
            sideInset = isFullscreen ? 20 : 12
            updateFullscreenIcon()
        }
    }

    /// 画面最亮处亮度（0…1）：>0.6 用 35% 黑，否则 15%。
    var pictureBrightness: Double = 0 {
        didSet { if abs(oldValue - pictureBrightness) > 0.01 { updateScrim() } }
    }

    // MARK: 子视图

    // 控制层不做毛玻璃：只有顶部 64pt / 底部 120pt 的纯渐变遮罩，
    // 控件本身用半透明纯色底（黑 35%），视频画面始终看得清。
    private let topScrim = CAGradientLayer()
    private let bottomScrim = CAGradientLayer()
    private let scrimHost = UIView()

    private let topBar = PlayerPassthroughStackView()
    private let dismissButton = UIButton(type: .system)
    private let routePicker = AVRoutePickerView()
    private let moreButton = UIButton(type: .system)
    private let pauseIcon = UIImageView(image: UIImage(
        systemName: "play.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 72, weight: .regular)
    ))

    private let bottomStack = PlayerPassthroughStackView()
    let scrubber = PlayerScrubberView()
    private let bottomRow = PlayerPassthroughStackView()
    private let playButton = UIButton(type: .system)
    private let rateButton = UIButton(type: .system)
    private let qualityButton = UIButton(type: .system)
    private let settingsButton = UIButton(type: .system)
    private let fullscreenButton = UIButton(type: .system)

    private var sideInset: CGFloat = 12

    // MARK: 初始化

    init(playback: MobilePlaybackController) {
        self.playback = playback
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isUserInteractionEnabled = true

        scrimHost.translatesAutoresizingMaskIntoConstraints = false
        scrimHost.isUserInteractionEnabled = false
        scrimHost.layer.addSublayer(topScrim)
        scrimHost.layer.addSublayer(bottomScrim)
        addSubview(scrimHost)

        buildTopBar()
        buildPauseIcon()
        buildBottom()
        addSubview(topBar)
        addSubview(pauseIcon)
        addSubview(bottomStack)

        for sub in [scrimHost, topBar, pauseIcon, bottomStack] {
            sub.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            scrimHost.topAnchor.constraint(equalTo: topAnchor),
            scrimHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrimHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrimHost.bottomAnchor.constraint(equalTo: bottomAnchor),

            topBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: sideInset),
            topBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -sideInset),
            topBar.heightAnchor.constraint(equalToConstant: 44),

            pauseIcon.centerXAnchor.constraint(equalTo: centerXAnchor),
            pauseIcon.centerYAnchor.constraint(equalTo: centerYAnchor),

            bottomStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: sideInset),
            bottomStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -sideInset),
            bottomStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])

        updateScrim()
        refresh()
        // 记下顶栏的垂直约束，顶部安全区变化时直接改 constant。
        topBarTopConstraint = topBar.topAnchor.constraint(equalTo: topAnchor, constant: topSafeInset + 2)
        topBarTopConstraint?.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 控制层只在按钮、进度条、投屏控件上接触摸；空白处的点击交给下面的手势层
    /// （单击收起控制层、双击播放/暂停、长按倍速），和 SwiftUI 版一致。
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, alpha > 0.01, !isHidden else { return nil }
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = sideInset
        topScrim.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 64)
        bottomScrim.frame = CGRect(x: 0, y: max(bounds.height - 120, 0), width: bounds.width, height: 120)
        topBar.layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        _ = side
    }

    // MARK: 构建

    private func buildTopBar() {
        topBar.axis = .horizontal
        topBar.alignment = .center
        topBar.spacing = 0
        topBar.distribution = .fill

        dismissButton.setImage(UIImage(
            systemName: "chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        ), for: .normal)
        dismissButton.tintColor = .white
        dismissButton.backgroundColor = Self.controlBackground
        dismissButton.layer.cornerRadius = 22
        dismissButton.clipsToBounds = true
        dismissButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        dismissButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        dismissButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        dismissButton.accessibilityLabel = "返回"
        dismissButton.accessibilityHint = "下拉关闭视频"
        dismissButton.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)

        routePicker.translatesAutoresizingMaskIntoConstraints = false
        routePicker.prioritizesVideoDevices = true
        routePicker.tintColor = .white
        routePicker.activeTintColor = .white
        routePicker.backgroundColor = Self.controlBackground
        routePicker.layer.cornerRadius = 22
        routePicker.clipsToBounds = true
        routePicker.widthAnchor.constraint(equalToConstant: 44).isActive = true
        routePicker.heightAnchor.constraint(equalToConstant: 44).isActive = true
        routePicker.accessibilityLabel = "投屏"
        // AVRoutePickerView 不是 UIControl：用不打断内部按钮的点击手势来“先暂停播放”。
        let routeTap = UITapGestureRecognizer(target: self, action: #selector(handleRoutePickerTouch))
        routeTap.cancelsTouchesInView = false
        routePicker.addGestureRecognizer(routeTap)

        moreButton.setImage(UIImage(
            systemName: "ellipsis",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        ), for: .normal)
        moreButton.tintColor = .white
        moreButton.backgroundColor = Self.controlBackground
        moreButton.layer.cornerRadius = 22
        moreButton.clipsToBounds = true
        moreButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        moreButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        moreButton.accessibilityLabel = "更多"
        moreButton.addAction(UIAction { [weak self] _ in self?.onMore?() }, for: .touchUpInside)

        topBar.addArrangedSubview(dismissButton)
        topBar.addArrangedSubview(UIView())
        topBar.addArrangedSubview(moreButton)
    }

    /// 弹系统路由选择器（AirPlay）：点投屏控件本身会走系统 UI，
    /// 详情页的「投屏」按钮则用这个方法把同一个控件叫起来。
    /// 返回 false = 没找到系统按钮（调用方可以回落）。
    @discardableResult
    func presentRoutePicker() -> Bool {
        // 系统路由选择器只有在屏幕上可见时点击才有效；控制层收起或不在窗口里时
        // 交给调用方回落到 App 自己的投屏设备列表，避免点了没反应。
        guard routePicker.window != nil, !routePicker.isHidden,
              let button = routePicker.subviews.compactMap({ $0 as? UIButton }).first else { return false }
        button.sendActions(for: .touchUpInside)
        return true
    }

    @objc private func handleRoutePickerTouch() {
        onRoutePickerTouch?()
    }

    private func buildPauseIcon() {
        pauseIcon.tintColor = UIColor.white.withAlphaComponent(0.9)
        pauseIcon.contentMode = .scaleAspectFit
        pauseIcon.isUserInteractionEnabled = false
        pauseIcon.isAccessibilityElement = false
        pauseIcon.isHidden = true
        pauseIcon.alpha = 0
    }

    private func buildBottom() {
        bottomStack.axis = .vertical
        bottomStack.spacing = 8
        bottomStack.alignment = .fill
        bottomStack.addArrangedSubview(scrubber)

        bottomRow.axis = .horizontal
        bottomRow.alignment = .center
        bottomRow.spacing = 0

        configureBarButton(playButton)
        playButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.playback.togglePlayback()
            MobileHaptics.selection()
        }, for: .touchUpInside)

        configureBarButton(rateButton)
        rateButton.showsMenuAsPrimaryAction = true
        rateButton.menu = buildRateMenu()

        configureBarButton(qualityButton)
        qualityButton.showsMenuAsPrimaryAction = true
        qualityButton.menu = buildQualityMenu()

        // 设置（齿轮）：字幕 / 弹幕设置 / 播放设置 / 投屏到电视。
        configureBarButton(settingsButton)
        settingsButton.setImage(UIImage(
            systemName: "gearshape",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        ), for: .normal)
        settingsButton.accessibilityLabel = "播放设置"
        settingsButton.showsMenuAsPrimaryAction = true
        settingsButton.menu = buildMoreMenu()

        // 投屏：系统 AVRoutePickerView（点按弹系统路由选择器）。
        routePicker.translatesAutoresizingMaskIntoConstraints = false

        configureBarButton(fullscreenButton)
        fullscreenButton.addAction(UIAction { [weak self] _ in self?.onToggleFullscreen?() }, for: .touchUpInside)
        fullscreenButton.accessibilityLabel = "全屏"
        fullscreenButton.accessibilityHint = "进入全屏"
        updateFullscreenIcon()

        bottomRow.addArrangedSubview(playButton)
        bottomRow.addArrangedSubview(UIView())
        bottomRow.addArrangedSubview(rateButton)
        bottomRow.addArrangedSubview(qualityButton)
        bottomRow.addArrangedSubview(settingsButton)
        bottomRow.addArrangedSubview(routePicker)
        bottomRow.addArrangedSubview(fullscreenButton)

        bottomStack.addArrangedSubview(bottomRow)
    }

    /// 控件底色：半透明纯色（黑 35%），代替原来的毛玻璃。
    static let controlBackground = UIColor.black.withAlphaComponent(0.35)

    private func configureBarButton(_ button: UIButton) {
        button.tintColor = .white
        button.setTitleColor(.white, for: .normal)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Self.controlBackground
        button.layer.cornerRadius = 22
        button.clipsToBounds = true
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    // MARK: 菜单

    private func buildRateMenu() -> UIMenu {
        let rates: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
        let current = playback.playbackRate
        let actions = rates.map { rate -> UIAction in
            let isCurrent = abs(current - rate) < 0.001
            return UIAction(title: Self.rateText(rate), state: isCurrent ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.playback.setRate(rate)
                MobileHaptics.selection()
                self.rateButton.menu = self.buildRateMenu()
                self.refresh()
            }
        }
        return UIMenu(title: "倍速", options: .displayInline, children: actions)
    }

    private func buildQualityMenu() -> UIMenu {
        let qualities = playback.qualities
        guard !qualities.isEmpty else {
            return UIMenu(title: "清晰度", children: [UIAction(title: "暂无可用清晰度", attributes: .disabled) { _ in }])
        }
        let current = playback.selectedQuality
        let actions = qualities.map { quality -> UIAction in
            let isCurrent = current?.id == quality.id
            return UIAction(title: Self.qualityText(quality), state: isCurrent ? .on : .off) { [weak self] _ in
                guard let self else { return }
                Task { await self.playback.switchQuality(quality) }
                MobileHaptics.selection()
                self.qualityButton.menu = self.buildQualityMenu()
                self.refresh()
            }
        }
        return UIMenu(title: "清晰度", children: actions)
    }

    private func buildMoreMenu() -> UIMenu {
        let playback = self.playback

        // 字幕
        let hasSubtitles = !playback.subtitles.isEmpty
        let subtitlesOn = playback.selectedSubtitle != nil
        let subtitleToggle = UIAction(
            title: "字幕",
            attributes: hasSubtitles ? [] : .disabled,
            state: subtitlesOn ? .on : .off
        ) { [weak self] _ in
            guard let self else { return }
            Task {
                if self.playback.selectedSubtitle != nil {
                    await self.playback.loadSubtitle(nil)
                } else if let first = self.playback.subtitles.first {
                    await self.playback.loadSubtitle(first)
                }
                self.settingsButton.menu = self.buildMoreMenu()
            }
        }
        var subtitleChildren: [UIMenuElement] = [subtitleToggle]
        if hasSubtitles {
            let tracks = playback.subtitles.map { subtitle -> UIAction in
                UIAction(title: subtitle.displayLabel, state: playback.selectedSubtitle?.id == subtitle.id ? .on : .off) { [weak self] _ in
                    guard let self else { return }
                    Task { await self.playback.loadSubtitle(subtitle) }
                    self.settingsButton.menu = self.buildMoreMenu()
                }
            }
            if !tracks.isEmpty {
                subtitleChildren.append(UIMenu(title: "字幕轨道", children: tracks))
                subtitleChildren.append(UIAction(title: "关闭字幕") { [weak self] _ in
                    guard let self else { return }
                    Task { await self.playback.loadSubtitle(nil) }
                    self.settingsButton.menu = self.buildMoreMenu()
                })
            }
        }

        // 弹幕设置
        let danmakuToggle = UIAction(title: "显示弹幕", state: playback.danmakuEnabled ? .on : .off) { [weak self] _ in
            guard let self else { return }
            self.playback.danmakuEnabled.toggle()
            MobileHaptics.selection()
            self.settingsButton.menu = self.buildMoreMenu()
        }
        let opacityMenu = UIMenu(title: "透明度", children: [0.25, 0.5, 0.75, 1.0].map { value in
            UIAction(title: "\(Int(value * 100))%", state: abs(playback.danmakuOpacity - value) < 0.01 ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.playback.danmakuOpacity = value
                self.settingsButton.menu = self.buildMoreMenu()
            }
        })
        let fontMenu = UIMenu(title: "字号", children: [0.6, 0.8, 1.0, 1.2, 1.4, 1.6].map { value in
            UIAction(title: Self.fontScaleText(value), state: abs(playback.danmakuFontScale - value) < 0.01 ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.playback.danmakuFontScale = value
                self.settingsButton.menu = self.buildMoreMenu()
            }
        })
        let speedMenu = UIMenu(title: "速度", children: [0.5, 1.0, 1.5, 2.0].map { value in
            UIAction(title: String(format: "%.1fx", value), state: abs(playback.danmakuSpeed - value) < 0.01 ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.playback.danmakuSpeed = value
                self.settingsButton.menu = self.buildMoreMenu()
            }
        })
        let danmakuMenu = UIMenu(title: "弹幕设置", children: [danmakuToggle, opacityMenu, fontMenu, speedMenu])

        var children: [UIMenuElement] = [subtitleToggle]
        if subtitleChildren.count > 1 {
            children.append(UIMenu(title: "字幕轨道", children: Array(subtitleChildren.dropFirst(1))))
        }
        children.append(danmakuMenu)
        children.append(UIAction(title: "播放设置", image: UIImage(systemName: "gearshape")) { [weak self] _ in
            self?.onOpenShareSheet?()
        })
        children.append(UIAction(title: "投屏到电视", image: UIImage(systemName: "tv.and.mediabox")) { [weak self] _ in
            self?.onCast?()
        })
        return UIMenu(title: "", children: children)
    }

    // MARK: 刷新

    /// 把播放控制器的当前状态刷到控件上（由 VC 在状态变化时调用）。
    func refresh() {
        guard !playback.isScrubbing else { return }
        let elapsed = playback.currentTime
        scrubber.update(elapsed: elapsed, duration: playback.duration, scrubbing: false)
        updatePlayIcon()
        rateButton.setTitle(Self.rateText(playback.playbackRate), for: .normal)
        qualityButton.setTitle(qualityLabel(), for: .normal)
        updatePauseIcon()
    }

    /// 拖动进度条时刷新（进度条自己处理滑块位置）。
    func refreshDuringScrub() {
        scrubber.update(elapsed: playback.scrubTime, duration: playback.duration, scrubbing: true)
        updatePlayIcon()
    }

    func refreshMenu() {
        settingsButton.menu = buildMoreMenu()
        rateButton.menu = buildRateMenu()
        qualityButton.menu = buildQualityMenu()
    }

    private func updatePlayIcon() {
        let name = playback.isPlaying ? "pause.fill" : "play.fill"
        playButton.setImage(UIImage(
            systemName: name,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .regular)
        ), for: .normal)
        playButton.accessibilityLabel = playback.isPlaying ? "暂停" : "播放"
    }

    private func updatePauseIcon() {
        let shouldShow = !playback.isPlaying
        guard pauseIcon.isHidden != !shouldShow else { return }
        if shouldShow {
            pauseIcon.isHidden = false
            if UIAccessibility.isReduceMotionEnabled {
                pauseIcon.alpha = 1
                pauseIcon.transform = .identity
            } else {
                pauseIcon.alpha = 0
                pauseIcon.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
                UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
                    self.pauseIcon.alpha = 1
                    self.pauseIcon.transform = .identity
                }
            }
        } else {
            pauseIcon.isHidden = true
            pauseIcon.alpha = 0
        }
    }

    private func updateFullscreenIcon() {
        let name = isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
        fullscreenButton.setImage(UIImage(
            systemName: name,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        ), for: .normal)
    }

    private func updateScrim() {
        let strength: CGFloat = pictureBrightness > 0.6 ? 0.35 : 0.15
        let scrim = UIColor.black.withAlphaComponent(strength).cgColor
        let clear = UIColor.black.withAlphaComponent(0).cgColor
        topScrim.colors = [scrim, clear]
        topScrim.locations = [0, 1]
        topScrim.startPoint = CGPoint(x: 0.5, y: 0)
        topScrim.endPoint = CGPoint(x: 0.5, y: 1)
        bottomScrim.colors = [clear, scrim]
        bottomScrim.locations = [0, 1]
        bottomScrim.startPoint = CGPoint(x: 0.5, y: 0)
        bottomScrim.endPoint = CGPoint(x: 0.5, y: 1)
    }

    // MARK: 文案

    private func qualityLabel() -> String {
        if let label = playback.localQualityLabel { return label }
        if let selected = playback.selectedQuality { return Self.qualityText(selected) }
        if let first = playback.qualities.first { return Self.qualityText(first) }
        return "自动"
    }

    static func qualityText(_ quality: PlaybackQuality) -> String {
        if let height = quality.height, height > 0 { return "\(height)P" }
        let base = quality.label ?? "自动"
        return base.components(separatedBy: " · ").first ?? base
    }

    static func rateText(_ rate: Double) -> String {
        rate == rate.rounded() ? String(format: "%.0fx", rate) : String(format: "%gx", rate)
    }

    static func fontScaleText(_ value: Double) -> String {
        switch value {
        case ..<0.7: return "小"
        case ..<0.9: return "较小"
        case ..<1.1: return "标准"
        case ..<1.3: return "较大"
        default: return "大"
        }
    }
}

// MARK: - 进度条

/// 进度条：轨道 4（拖动 6）、已播白、滑块 14 只在拖动时显示；左右两端等宽时间。
@MainActor
final class PlayerScrubberView: UIView {

    var onScrubBegan: (() -> Void)?
    var onScrubChanged: (() -> Void)?
    var onScrubEnded: (() -> Void)?
    /// 无障碍快进 / 快退（秒）。
    var onStep: ((Double) -> Void)?

    /// 拖动中当前的进度时间（秒）。
    var currentScrubTime: Double {
        duration > 0 ? dragFraction * duration : elapsed
    }

    private let elapsedLabel = UILabel()
    private let durationLabel = UILabel()
    private let track = UIView()
    private let played = UIView()
    private let knob = UIView()
    private let bubble = PlayerPaddedLabel()

    private var elapsed: Double = 0
    private var duration: Double = 0
    private var isScrubbing = false
    private var dragFraction: Double = 0

    private var playedWidth: NSLayoutConstraint!
    private var trackHeight: NSLayoutConstraint!
    private var playedHeight: NSLayoutConstraint!

    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true

        let font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        for label in [elapsedLabel, durationLabel] {
            label.font = font
            label.textColor = UIColor.white.withAlphaComponent(0.78)
            label.translatesAutoresizingMaskIntoConstraints = false
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        elapsedLabel.text = "00:00"
        durationLabel.text = "00:00"
        elapsedLabel.isAccessibilityElement = false
        durationLabel.isAccessibilityElement = false
        addSubview(elapsedLabel)
        addSubview(durationLabel)

        track.backgroundColor = UIColor.white.withAlphaComponent(0.3)
        track.layer.cornerRadius = 2
        track.translatesAutoresizingMaskIntoConstraints = false
        addSubview(track)

        played.backgroundColor = .white
        played.layer.cornerRadius = 2
        played.translatesAutoresizingMaskIntoConstraints = false
        addSubview(played)

        knob.backgroundColor = .white
        knob.layer.cornerRadius = 7
        knob.layer.shadowColor = UIColor.white.withAlphaComponent(0.3).cgColor
        knob.layer.shadowRadius = 2
        knob.layer.shadowOpacity = 1
        knob.layer.shadowOffset = .zero
        knob.isHidden = true
        knob.isUserInteractionEnabled = false
        addSubview(knob)

        bubble.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        bubble.textColor = .white
        bubble.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        bubble.layer.cornerRadius = 6
        bubble.layer.cornerCurve = .continuous
        bubble.clipsToBounds = true
        bubble.insets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        bubble.isHidden = true
        bubble.isUserInteractionEnabled = false
        addSubview(bubble)

        trackHeight = track.heightAnchor.constraint(equalToConstant: 4)
        playedHeight = played.heightAnchor.constraint(equalToConstant: 4)
        playedWidth = played.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            elapsedLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            elapsedLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            durationLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            durationLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            track.leadingAnchor.constraint(equalTo: elapsedLabel.trailingAnchor, constant: 8),
            track.trailingAnchor.constraint(equalTo: durationLabel.leadingAnchor, constant: -8),
            track.centerYAnchor.constraint(equalTo: centerYAnchor),
            trackHeight,

            played.leadingAnchor.constraint(equalTo: track.leadingAnchor),
            played.centerYAnchor.constraint(equalTo: track.centerYAnchor),
            playedHeight,
            playedWidth,
        ])

        addGestureRecognizer(pan)
        isAccessibilityElement = true
        accessibilityLabel = "播放进度"
        accessibilityTraits = .adjustable
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityIncrement() { onStep?(5) }
    override func accessibilityDecrement() { onStep?(-5) }

    /// 由 VC 刷新：非拖动状态下的进度。
    func update(elapsed: Double, duration: Double, scrubbing: Bool) {
        self.elapsed = elapsed
        self.duration = duration
        self.isScrubbing = scrubbing
        elapsedLabel.text = MobileFormat.clock(elapsed)
        durationLabel.text = MobileFormat.clock(duration)
        if scrubbing, duration > 0 {
            dragFraction = min(max(elapsed / duration, 0), 1)
        }
        applyLayout()
    }

    private var trackWidth: CGFloat {
        max(track.bounds.width, 1)
    }

    private func applyLayout() {
        let fraction = isScrubbing ? dragFraction : (duration > 0 ? min(max(elapsed / duration, 0), 1) : 0)
        let width = trackWidth
        let barHeight: CGFloat = isScrubbing ? 6 : 4
        trackHeight.constant = barHeight
        playedHeight.constant = barHeight
        track.layer.cornerRadius = barHeight / 2
        played.layer.cornerRadius = barHeight / 2
        playedWidth.constant = width * CGFloat(fraction)
        knob.isHidden = !isScrubbing
        bubble.isHidden = !isScrubbing
        if isScrubbing {
            let knobX = track.frame.minX + width * CGFloat(fraction)
            knob.frame = CGRect(x: knobX - 7, y: track.frame.midY - 7, width: 14, height: 14)
            bubble.text = MobileFormat.clock(elapsed)
            let size = bubble.sizeThatFits(CGSize(width: 200, height: 24))
            let bx = min(max(knobX - size.width / 2, 4), bounds.width - size.width - 4)
            bubble.frame = CGRect(x: bx, y: max(track.frame.minY - 30, -22), width: size.width, height: 24)
        }
        accessibilityValue = "\(elapsedLabel.text ?? "") / \(durationLabel.text ?? "")"
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyLayout()
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let location = recognizer.location(in: self)
        let x = min(max(location.x - track.frame.minX, 0), trackWidth)
        let fraction = Double(x / trackWidth)
        switch recognizer.state {
        case .began:
            if duration <= 0 { return }
            isScrubbing = true
            dragFraction = fraction
            elapsed = fraction * duration
            onScrubBegan?()
            applyLayout()
            onScrubChanged?()
        case .changed:
            guard isScrubbing, duration > 0 else { return }
            dragFraction = fraction
            elapsed = fraction * duration
            applyLayout()
            onScrubChanged?()
        case .ended, .cancelled, .failed:
            guard isScrubbing else { return }
            isScrubbing = false
            knob.isHidden = true
            bubble.isHidden = true
            onScrubEnded?()
        default:
            break
        }
    }
}
