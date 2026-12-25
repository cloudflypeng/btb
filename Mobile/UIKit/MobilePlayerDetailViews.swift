import AVKit
import UIKit

// MARK: - 视频详情页（设计规格 §18）

// MARK: - 文案

enum PlayerDetailCopy {
    static func relativeDay(_ date: Date?) -> String {
        guard let date else { return "" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: Date())
        ).day ?? 0
        if days > 0, days < 7 { return "\(days)天前" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
}

final class PlayerDetailOwnerRow: UIView {
    private let followButton = UIButton(type: .system)
    private let followLabel = UILabel()

    var onToggleFollow: (() -> Void)?

    init(avatarURL: URL?, name: String, followed: Bool, mid: Int64? = nil, bvid: String? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: avatarURL, size: 36)
        addSubview(avatar)

        let nameLabel = UILabel(
            text: name.isEmpty ? "UP主" : name,
            font: AppleUI.semanticFont(.subheadline, weight: .semibold),
            color: .white
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        addSubview(nameLabel)
        avatar.bindProfile(mid: mid, name: name, avatarURL: avatarURL, bvid: bvid)
        nameLabel.bindProfile(mid: mid, name: name, avatarURL: avatarURL, bvid: bvid)

        followLabel.text = followed ? "已关注" : "+ 关注"
        followLabel.font = AppleUI.font(size: 13, weight: .semibold, textStyle: .footnote)
        followLabel.textColor = followed ? AppleUI.Role.textSecondary : .white
        followLabel.textAlignment = .center
        followLabel.isUserInteractionEnabled = false
        followLabel.translatesAutoresizingMaskIntoConstraints = false
        followButton.addSubview(followLabel)

        followButton.translatesAutoresizingMaskIntoConstraints = false
        followButton.backgroundColor = .clear
        followButton.layer.cornerRadius = 16
        followButton.layer.cornerCurve = .continuous
        followButton.clipsToBounds = true
        followButton.addAction(UIAction { [weak self] _ in self?.onToggleFollow?() }, for: .touchUpInside)
        followButton.accessibilityLabel = followed ? "已关注" : "关注"
        followButton.accessibilityTraits = .button
        addSubview(followButton)

        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor),
            avatar.centerYAnchor.constraint(equalTo: centerYAnchor),

            heightAnchor.constraint(equalToConstant: 44),

            nameLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 10),
            nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: followButton.leadingAnchor, constant: -12),

            followLabel.leadingAnchor.constraint(equalTo: followButton.leadingAnchor, constant: 16),
            followLabel.trailingAnchor.constraint(equalTo: followButton.trailingAnchor, constant: -16),
            followLabel.centerYAnchor.constraint(equalTo: followButton.centerYAnchor),

            followButton.heightAnchor.constraint(equalToConstant: 44),
            followButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 76),

            followButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            followButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class PlayerDetailActionButton: UIButton {
    enum Glyph {
        case symbol(String)
        case coin
        case share
    }

    private let circle = UIView()
    private let glyphView: UIView
    private let captionLabel = UILabel()

    init(glyph: Glyph, caption: String, active: Bool, onTap: (() -> Void)? = nil) {
        switch glyph {
        case .symbol(let name):
            let image = UIImageView(image: UIImage(
                systemName: name,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
            ))
            image.contentMode = .center
            glyphView = image
        case .coin:
            glyphView = PlayerGlyphView(kind: .coin, color: .white, size: 18)
        case .share:
            glyphView = PlayerGlyphView(kind: .share, color: .white, size: 18)
        }
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let glyphTint = active ? PlayerPalette.accent : .white
        if let image = glyphView as? UIImageView { image.tintColor = glyphTint }
        if let custom = glyphView as? PlayerGlyphView { custom.setColor(glyphTint) }
        glyphView.translatesAutoresizingMaskIntoConstraints = false

        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.backgroundColor = .clear
        circle.layer.cornerRadius = 22
        circle.layer.cornerCurve = .continuous
        circle.isUserInteractionEnabled = false
        circle.addSubview(glyphView)

        captionLabel.text = caption
        captionLabel.font = AppleUI.font(AppleUI.Typeface.meta)
        captionLabel.textColor = active ? PlayerPalette.accent : AppleUI.Role.textSecondary
        captionLabel.textAlignment = .center
        captionLabel.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [circle, captionLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            // 按钮与 44 圆同宽：操作行用 equalSpacing 时圆心即等距且贴 16 页边。
            widthAnchor.constraint(equalToConstant: 58),
            circle.widthAnchor.constraint(equalToConstant: 18),
            circle.heightAnchor.constraint(equalToConstant: 44),
            glyphView.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            glyphView.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            glyphView.widthAnchor.constraint(equalToConstant: 18),
            glyphView.heightAnchor.constraint(equalToConstant: 18),

            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        if let onTap {
            addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        }
        applyPlainPressFeedback()
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = caption
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class PlayerDetailSeparator: UIView {
    init(height: CGFloat = 0.5) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.hairline
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 悬浮圆钮

final class PlayerFloatingCircleButton: UIControl {
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let iconView = UIImageView()

    init(systemImage: String, accessibilityLabel: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.isUserInteractionEnabled = false
        blurView.layer.cornerRadius = 22
        blurView.layer.cornerCurve = .continuous
        blurView.clipsToBounds = true
        addSubview(blurView)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tintColor = .white
        iconView.contentMode = .center
        iconView.isUserInteractionEnabled = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(equalToConstant: 44),

            blurView.centerXAnchor.constraint(equalTo: centerXAnchor),
            blurView.centerYAnchor.constraint(equalTo: centerYAnchor),
            blurView.widthAnchor.constraint(equalToConstant: 44),
            blurView.heightAnchor.constraint(equalToConstant: 44),

            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),
        ])

        setIcon(systemImage, accessibilityLabel: accessibilityLabel)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setIcon(_ systemImage: String, accessibilityLabel: String? = nil) {
        iconView.image = UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        )
        if let accessibilityLabel {
            self.accessibilityLabel = accessibilityLabel
        }
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.blurView.alpha = self.isHighlighted ? 0.65 : 1
            }
        }
    }
}

// MARK: - 进度条

final class PlayerDetailProgressView: UIView {
    var onScrubBegan: (() -> Void)?
    var onScrubChanged: (() -> Void)?
    var onScrubEnded: (() -> Void)?
    var onSeekFraction: ((Double) -> Void)?
    var onStep: ((Double) -> Void)?

    var currentScrubTime: Double {
        duration > 0 ? dragFraction * duration : elapsed
    }

    private let trackArea = UIView()
    private let track = UIView()
    private let played = UIView()
    private let thumb = UIView()
    private let elapsedLabel = UILabel()
    private let durationLabel = UILabel()

    private var elapsed: Double = 0
    private var duration: Double = 0
    private var isScrubbing = false
    private var dragFraction: Double = 0

    private let trackInset: CGFloat = 1

    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = true

        track.backgroundColor = AppleUI.Role.textTertiary.withAlphaComponent(0.3)
        track.layer.cornerRadius = 2
        track.layer.cornerCurve = .continuous
        track.isUserInteractionEnabled = false
        trackArea.addSubview(track)

        played.backgroundColor = PlayerPalette.accent
        played.layer.cornerRadius = 2
        played.layer.cornerCurve = .continuous
        played.isUserInteractionEnabled = false
        trackArea.addSubview(played)

        thumb.backgroundColor = PlayerPalette.accent
        thumb.layer.cornerRadius = 7.5
        thumb.layer.borderWidth = 0
        thumb.layer.borderColor = UIColor.white.cgColor
        thumb.isUserInteractionEnabled = false
        trackArea.addSubview(thumb)

        trackArea.translatesAutoresizingMaskIntoConstraints = false
        trackArea.isUserInteractionEnabled = false
        addSubview(trackArea)

        let timeFont = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        for label in [elapsedLabel, durationLabel] {
            label.font = timeFont
            label.textColor = .white
            label.translatesAutoresizingMaskIntoConstraints = false
            label.isAccessibilityElement = false
            addSubview(label)
        }
        elapsedLabel.text = "00:00"
        durationLabel.text = "00:00"
        elapsedLabel.textAlignment = .left
        durationLabel.textAlignment = .right

        NSLayoutConstraint.activate([
            trackArea.topAnchor.constraint(equalTo: topAnchor, constant: 23),
            trackArea.leadingAnchor.constraint(equalTo: leadingAnchor),
            trackArea.trailingAnchor.constraint(equalTo: trailingAnchor),
            trackArea.heightAnchor.constraint(equalToConstant: 12),

            elapsedLabel.topAnchor.constraint(equalTo: topAnchor),
            elapsedLabel.leadingAnchor.constraint(equalTo: leadingAnchor),

            durationLabel.topAnchor.constraint(equalTo: topAnchor),
            durationLabel.trailingAnchor.constraint(equalTo: trailingAnchor),

        ])

        addGestureRecognizer(pan)
        addGestureRecognizer(tap)

        isAccessibilityElement = true
        accessibilityLabel = "播放进度"
        accessibilityTraits = .adjustable
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityIncrement() { onStep?(10) }
    override func accessibilityDecrement() { onStep?(-10) }

    func update(elapsed: Double, duration: Double, scrubbing: Bool) {
        self.elapsed = elapsed
        self.duration = duration
        self.isScrubbing = scrubbing
        if scrubbing, duration > 0 {
            dragFraction = min(max(elapsed / duration, 0), 1)
        }
        elapsedLabel.text = MobileFormat.clock(elapsed)
        durationLabel.text = MobileFormat.clock(duration)
        accessibilityValue = "\(elapsedLabel.text ?? "") / \(durationLabel.text ?? "")"
        setNeedsLayout()
    }

    private var fraction: Double {
        isScrubbing ? dragFraction : (duration > 0 ? min(max(elapsed / duration, 0), 1) : 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = trackArea.bounds
        guard area.width > 0 else { return }
        let trackWidth = max(area.width - trackInset * 2, 1)
        let trackHeight: CGFloat = 4
        track.frame = CGRect(
            x: trackInset,
            y: (area.height - trackHeight) / 2,
            width: trackWidth,
            height: trackHeight
        )
        let playedWidth = trackWidth * CGFloat(fraction)
        played.frame = CGRect(
            x: trackInset,
            y: track.frame.minY,
            width: playedWidth,
            height: trackHeight
        )
        let thumbSize: CGFloat = 15
        thumb.frame = CGRect(
            x: trackInset + playedWidth - thumbSize / 2,
            y: (area.height - thumbSize) / 2,
            width: thumbSize,
            height: thumbSize
        )
    }

    private func fraction(at point: CGPoint) -> Double {
        let width = max(trackArea.bounds.width - trackInset * 2, 1)
        let x = min(max(point.x - trackInset, 0), width)
        return Double(x / width)
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard duration > 0 else { return }
        onSeekFraction?(fraction(at: recognizer.location(in: self)))
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let location = recognizer.location(in: self)
        let f = fraction(at: location)
        switch recognizer.state {
        case .began:
            guard duration > 0 else { return }
            isScrubbing = true
            dragFraction = f
            elapsed = f * duration
            elapsedLabel.text = MobileFormat.clock(elapsed)
            setNeedsLayout()
            onScrubBegan?()
            onScrubChanged?()
        case .changed:
            guard isScrubbing, duration > 0 else { return }
            dragFraction = f
            elapsed = f * duration
            elapsedLabel.text = MobileFormat.clock(elapsed)
            setNeedsLayout()
            onScrubChanged?()
        case .ended, .cancelled, .failed:
            guard isScrubbing else { return }
            isScrubbing = false
            onScrubEnded?()
        default:
            break
        }
    }
}

enum PlayerPalette {
    static let surface = UIColor(white: 22/255, alpha: 1)
    static let control = UIColor(white: 40/255, alpha: 1)
    static let secondary = UIColor(white: 170/255, alpha: 1)
    static let accent = UIColor(red: 1, green: 131/255, blue: 82/255, alpha: 1)
}

final class PlayerResizeHandle: UIView {
    var onAdjust: ((CGFloat) -> Void)?
    override func accessibilityIncrement() { onAdjust?(30) }
    override func accessibilityDecrement() { onAdjust?(-30) }
}

final class PlayerDetailCardView: UIView, AVRoutePickerViewDelegate {
    var onPlayPause: (() -> Void)?
    var onSeekBackward: (() -> Void)?
    var onSeekForward: (() -> Void)?
    var onFullscreen: (() -> Void)?
    var onCastTouch: (() -> Void)?
    var onExpand: (() -> Void)?
    let progressView = PlayerDetailProgressView()
    let handle = PlayerResizeHandle()
    let more = UIButton(type: .system)
    private let title = UILabel()
    private let meta = UILabel()
    private let time = UILabel()
    private let picker = AVRoutePickerView()
    private let back = UIButton(type: .system)
    private let play = UIButton(type: .system)
    private let forward = UIButton(type: .system)
    private let fullscreen = UIButton(type: .system)
    private let skeleton = UIView()
    private let grip = UIView()
    private var normal: [UIView] { [title, meta, progressView, picker, back, forward, fullscreen] }
    private var compact = false
    private var loading = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = PlayerPalette.surface
        clipsToBounds = true
        for item in normal + [play, time, handle, skeleton] { addSubview(item) }
        progressView.translatesAutoresizingMaskIntoConstraints = true
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        title.textAlignment = .center
        title.textColor = .white
        title.isUserInteractionEnabled = true
        title.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(expand)))
        meta.font = .systemFont(ofSize: 15)
        meta.textColor = PlayerPalette.secondary
        meta.textAlignment = .center
        time.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        time.adjustsFontSizeToFitWidth = true
        time.textColor = .white
        more.accessibilityIdentifier = "player.more"
        more.accessibilityLabel = "更多"
        more.tintColor = PlayerPalette.secondary
        more.setImage(UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)), for: .normal)
        addSubview(more)
        picker.prioritizesVideoDevices = true
        picker.tintColor = .white
        picker.activeTintColor = PlayerPalette.accent
        picker.accessibilityLabel = "投屏"
        picker.delegate = self
        for button in [back, play, forward, fullscreen] {
            button.tintColor = .white
            if button !== fullscreen { button.backgroundColor = PlayerPalette.control }
        }
        play.accessibilityIdentifier = "player.play"
        back.setImage(UIImage(systemName: "gobackward.10"), for: .normal)
        back.accessibilityLabel = "后退 10 秒"
        forward.setImage(UIImage(systemName: "goforward.10"), for: .normal)
        forward.accessibilityLabel = "快进 10 秒"
        fullscreen.setImage(UIImage(systemName: "arrow.up.left.and.arrow.down.right"), for: .normal)
        fullscreen.accessibilityLabel = "全屏"
        play.addAction(UIAction { [weak self] _ in self?.onPlayPause?() }, for: .touchUpInside)
        back.addAction(UIAction { [weak self] _ in self?.onSeekBackward?() }, for: .touchUpInside)
        forward.addAction(UIAction { [weak self] _ in self?.onSeekForward?() }, for: .touchUpInside)
        fullscreen.addAction(UIAction { [weak self] _ in self?.onFullscreen?() }, for: .touchUpInside)
        handle.isAccessibilityElement = true
        handle.accessibilityTraits = .adjustable
        handle.accessibilityLabel = "视频高度"
        handle.accessibilityIdentifier = "player.resize"
        grip.backgroundColor = .gray
        grip.layer.cornerRadius = 2
        handle.addSubview(grip)
        for _ in 0..<2 {
            let bar = UIView()
            bar.backgroundColor = PlayerPalette.control
            bar.layer.cornerRadius = 7
            skeleton.addSubview(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError() }
    @objc private func expand() { onExpand?() }

    func setMode(compact: Bool, portrait: Bool) {
        self.compact = compact
        handle.isHidden = !compact || !portrait
        time.isHidden = !compact || loading
        normal.forEach { $0.isHidden = compact || loading }
        skeleton.isHidden = !loading
        layer.cornerRadius = compact ? 29 : 44
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, x = w / 2
        title.frame = CGRect(x: 56, y: 6, width: w - 112, height: 44)
        meta.frame = CGRect(x: 56, y: 49, width: w - 112, height: 24)
        more.frame = CGRect(x: w - 55, y: compact ? 7 : 25, width: 44, height: 44)
        progressView.frame = CGRect(x: 22, y: 91, width: w - 44, height: 44)
        picker.frame = CGRect(x: 10, y: 148, width: 44, height: 44)
        fullscreen.frame = CGRect(x: w - 54, y: 148, width: 44, height: 44)
        let half = min(52, max(32, x - 116))
        back.frame = CGRect(x: x - half - 62, y: 143, width: 54, height: 54)
        forward.frame = CGRect(x: x + half + 8, y: 143, width: 54, height: 54)
        play.frame = compact ? CGRect(x: w - 115, y: 7, width: 56, height: 44) : CGRect(x: x - half, y: 143, width: half * 2, height: 54)
        for b in [back, play, forward] { b.layer.cornerRadius = b.bounds.height / 2 }
        time.frame = CGRect(x: 20, y: 0, width: handle.isHidden ? w - 142 : x - 54, height: 58)
        handle.frame = CGRect(x: x - 32, y: 0, width: 64, height: 44)
        grip.frame = CGRect(x: 14, y: 5, width: 36, height: 4)
        skeleton.frame = bounds
        skeleton.subviews[0].frame = CGRect(x: x - 100, y: compact ? 20 : 24, width: 200, height: 18)
        skeleton.subviews[1].frame = CGRect(x: x - 72, y: 54, width: 144, height: 14)
    }

    func configure(title: String, subtitle: String, loading: Bool, enabled: Bool, playing: Bool) {
        self.title.text = title
        meta.text = subtitle
        self.loading = loading
        skeleton.isHidden = !loading
        normal.forEach { $0.isHidden = compact || loading }
        play.isHidden = loading
        time.isHidden = !compact || loading
        for control in [back, play, forward, fullscreen] { control.isEnabled = enabled }
        progressView.isUserInteractionEnabled = enabled
        setPlaying(playing)
    }

    func setPlaying(_ playing: Bool) {
        let label = playing ? "暂停" : "播放"
        guard play.accessibilityLabel != label else { return }
        play.setImage(UIImage(systemName: playing ? "pause.fill" : "play.fill"), for: .normal)
        play.accessibilityLabel = label
    }

    func updateProgress(elapsed: Double, duration: Double, scrubbing: Bool) {
        progressView.update(elapsed: elapsed, duration: duration, scrubbing: scrubbing)
        time.text = "\(MobileFormat.clock(elapsed))   /   \(MobileFormat.clock(duration))"
    }

    func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) { onCastTouch?() }
}
