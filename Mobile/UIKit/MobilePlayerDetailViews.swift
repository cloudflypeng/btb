import AVKit
import UIKit

// MARK: - 视频详情页（设计规格 §18）

// MARK: - 文案

enum PlayerDetailCopy {
    /// 相对日期：今天 / 昨天 / N 天前 / M月d日。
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

// MARK: - 数据行

/// 元数据行：「UP 名 · 32.4万播放 · 598 弹幕 · 昨天」。
///
/// 数字用等宽数字（monospacedDigit），其余用 13 灰。
final class PlayerDetailStatsRow: UIView {
    init(upName: String, viewCount: Int, danmakuCount: Int, dateText: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let name = UILabel(
            text: upName.isEmpty ? "UP主" : upName,
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.Role.textSecondary
        )
        name.lineBreakMode = .byTruncatingTail
        name.setContentHuggingPriority(.required, for: .horizontal)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(name)

        if viewCount > 0 {
            stack.addArrangedSubview(Self.separator())
            stack.addArrangedSubview(Self.statLabel(number: MobileFormat.count(viewCount), suffix: "播放"))
        }
        if danmakuCount > 0 {
            stack.addArrangedSubview(Self.separator())
            stack.addArrangedSubview(Self.statLabel(number: MobileFormat.count(danmakuCount), suffix: " 弹幕"))
        }
        if !dateText.isEmpty {
            stack.addArrangedSubview(Self.separator())
            let date = UILabel(
                text: dateText,
                font: AppleUI.font(AppleUI.Typeface.caption),
                color: AppleUI.Role.textSecondary
            )
            date.setContentHuggingPriority(.required, for: .horizontal)
            date.setContentCompressionResistancePriority(.required, for: .horizontal)
            stack.addArrangedSubview(date)
        }

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(spacer)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func separator() -> UILabel {
        let label = UILabel(
            text: "·",
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.Role.textTertiary
        )
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    /// 数字（等宽）+ 单位（常规）拼成一段。
    private static func statLabel(number: String, suffix: String) -> UILabel {
        let base = AppleUI.font(AppleUI.Typeface.caption)
        let mono = AppleUI.font(AppleUI.Typeface.caption, numeric: true)
        let text = NSMutableAttributedString(
            string: number,
            attributes: [.font: mono, .foregroundColor: AppleUI.Role.textSecondary]
        )
        text.append(NSAttributedString(
            string: suffix,
            attributes: [.font: base, .foregroundColor: AppleUI.Role.textSecondary]
        ))
        let label = UILabel(text: nil, font: base, color: AppleUI.Role.textSecondary)
        label.attributedText = text
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }
}

// MARK: - UP 行

/// UP 行：头像 36 + 昵称 15 半粗 + 右侧品牌粉关注胶囊（高 32、圆角 16、13 半粗）。
final class PlayerDetailOwnerRow: UIView {
    private let followButton = UIButton(type: .system)
    private let followLabel = UILabel()

    var onToggleFollow: (() -> Void)?

    init(avatarURL: URL?, name: String, followed: Bool) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: avatarURL, size: 36)
        addSubview(avatar)

        let nameLabel = UILabel(
            text: name.isEmpty ? "UP主" : name,
            font: AppleUI.semanticFont(.subheadline, weight: .semibold),
            color: AppleUI.Role.textPrimary
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        addSubview(nameLabel)

        followLabel.text = followed ? "已关注" : "关注"
        followLabel.font = AppleUI.font(size: 13, weight: .semibold, textStyle: .footnote)
        followLabel.textColor = followed ? AppleUI.Role.textSecondary : AppleUI.Role.onBrand
        followLabel.textAlignment = .center
        followLabel.isUserInteractionEnabled = false
        followLabel.translatesAutoresizingMaskIntoConstraints = false
        followButton.addSubview(followLabel)

        followButton.translatesAutoresizingMaskIntoConstraints = false
        followButton.backgroundColor = followed ? AppleUI.Role.surface3 : AppleUI.Role.brand
        followButton.layer.cornerRadius = 16
        followButton.layer.cornerCurve = .continuous
        followButton.clipsToBounds = true
        followButton.addAction(UIAction { [weak self] _ in self?.onToggleFollow?() }, for: .touchUpInside)
        followButton.accessibilityLabel = followed ? "已关注" : "关注"
        followButton.accessibilityTraits = .button
        addSubview(followButton)

        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor),
            avatar.topAnchor.constraint(equalTo: topAnchor),
            avatar.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 36),

            nameLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 10),
            nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: followButton.leadingAnchor, constant: -12),

            followLabel.leadingAnchor.constraint(equalTo: followButton.leadingAnchor, constant: 16),
            followLabel.trailingAnchor.constraint(equalTo: followButton.trailingAnchor, constant: -16),
            followLabel.centerYAnchor.constraint(equalTo: followButton.centerYAnchor),

            followButton.heightAnchor.constraint(equalToConstant: 32),
            followButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 76),

            followButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            followButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 简介

/// 简介：15 次文字色，最多 4 行 + 品牌粉「展开」14。
final class PlayerDetailDescView: UIView {
    private let descLabel = UILabel()
    private let toggleButton = UIButton(type: .system)

    var onToggleExpand: (() -> Void)?

    init(text: String, expanded: Bool, showsToggle: Bool = true) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        descLabel.text = text
        descLabel.font = AppleUI.font(AppleUI.Typeface.body)
        descLabel.textColor = AppleUI.Role.textSecondary
        descLabel.numberOfLines = expanded ? 0 : 4
        descLabel.lineBreakMode = .byTruncatingTail
        descLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(descLabel)

        toggleButton.translatesAutoresizingMaskIntoConstraints = false
        toggleButton.setTitle(expanded ? "收起" : "展开", for: .normal)
        toggleButton.titleLabel?.font = AppleUI.font(size: 14, weight: .regular, textStyle: .footnote)
        toggleButton.setTitleColor(AppleUI.Role.brand, for: .normal)
        toggleButton.contentHorizontalAlignment = .leading
        toggleButton.addAction(UIAction { [weak self] _ in self?.onToggleExpand?() }, for: .touchUpInside)
        toggleButton.accessibilityLabel = expanded ? "收起简介" : "展开简介"
        toggleButton.isHidden = !showsToggle
        addSubview(toggleButton)

        NSLayoutConstraint.activate([
            descLabel.topAnchor.constraint(equalTo: topAnchor),
            descLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            descLabel.trailingAnchor.constraint(equalTo: trailingAnchor),

            toggleButton.leadingAnchor.constraint(equalTo: leadingAnchor),
            toggleButton.topAnchor.constraint(equalTo: descLabel.bottomAnchor, constant: 2),
            toggleButton.heightAnchor.constraint(equalToConstant: 28),
        ])
        if showsToggle {
            NSLayoutConstraint.activate([
                toggleButton.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        } else {
            NSLayoutConstraint.activate([
                descLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 操作行按钮

/// 操作行里的一个图标按钮：44 圆形底（三级面）+ 18 图标 + 12 标签。
///
/// 选中态图标与文字统一转品牌粉（`AppleUI.Role.brand`）；这一行不带数字。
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
            glyphView = PlayerGlyphView(kind: .coin, color: AppleUI.Role.textPrimary, size: 18)
        case .share:
            glyphView = PlayerGlyphView(kind: .share, color: AppleUI.Role.textPrimary, size: 18)
        }
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let glyphTint = active ? AppleUI.Role.brand : AppleUI.Role.textPrimary
        if let image = glyphView as? UIImageView { image.tintColor = glyphTint }
        if let custom = glyphView as? PlayerGlyphView { custom.setColor(glyphTint) }
        glyphView.translatesAutoresizingMaskIntoConstraints = false

        circle.translatesAutoresizingMaskIntoConstraints = false
        circle.backgroundColor = AppleUI.Role.surface3
        circle.layer.cornerRadius = 22
        circle.layer.cornerCurve = .continuous
        circle.isUserInteractionEnabled = false
        circle.addSubview(glyphView)
        addSubview(circle)

        captionLabel.text = caption
        captionLabel.font = AppleUI.font(AppleUI.Typeface.meta)
        captionLabel.textColor = active ? AppleUI.Role.brand : AppleUI.Role.textSecondary
        captionLabel.textAlignment = .center
        captionLabel.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [circle, captionLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            // 按钮与 44 圆同宽：操作行用 equalSpacing 时圆心即等距且贴 16 页边。
            widthAnchor.constraint(equalToConstant: 44),
            circle.widthAnchor.constraint(equalToConstant: 44),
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

/// 发丝线分隔。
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

/// 画面内的悬浮圆钮：视觉 36 圆（systemUltraThinMaterial 材质）、命中区 44、图标 16。
final class PlayerFloatingCircleButton: UIControl {
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let iconView = UIImageView()

    init(systemImage: String, accessibilityLabel: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.isUserInteractionEnabled = false
        blurView.layer.cornerRadius = 18
        blurView.layer.cornerCurve = .continuous
        blurView.clipsToBounds = true
        addSubview(blurView)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tintColor = AppleUI.Role.textPrimary
        iconView.contentMode = .center
        iconView.isUserInteractionEnabled = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(equalToConstant: 44),

            blurView.centerXAnchor.constraint(equalTo: centerXAnchor),
            blurView.centerYAnchor.constraint(equalTo: centerYAnchor),
            blurView.widthAnchor.constraint(equalToConstant: 36),
            blurView.heightAnchor.constraint(equalToConstant: 36),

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

/// 详情卡进度条：4pt 轨道（label3 30%）+ 品牌粉已播 + 12pt 滑块（白描边 2）+ 下方 6pt 两端 12 等宽时间。
final class PlayerDetailProgressView: UIView {
    var onScrubBegan: (() -> Void)?
    var onScrubChanged: (() -> Void)?
    var onScrubEnded: (() -> Void)?
    /// 点按轨道直接跳转（0…1 比例）。
    var onSeekFraction: ((Double) -> Void)?
    /// 无障碍快进 / 快退（秒）。
    var onStep: ((Double) -> Void)?

    /// 拖动中当前的进度时间（秒）。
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

    private let trackInset: CGFloat = 6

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

        played.backgroundColor = AppleUI.Role.brand
        played.layer.cornerRadius = 2
        played.layer.cornerCurve = .continuous
        played.isUserInteractionEnabled = false
        trackArea.addSubview(played)

        thumb.backgroundColor = AppleUI.Role.brand
        thumb.layer.cornerRadius = 6
        thumb.layer.borderWidth = 2
        thumb.layer.borderColor = UIColor.white.cgColor
        thumb.isUserInteractionEnabled = false
        trackArea.addSubview(thumb)

        trackArea.translatesAutoresizingMaskIntoConstraints = false
        trackArea.isUserInteractionEnabled = false
        addSubview(trackArea)

        let timeFont = AppleUI.font(AppleUI.Typeface.meta, numeric: true)
        for label in [elapsedLabel, durationLabel] {
            label.font = timeFont
            label.textColor = AppleUI.Role.textSecondary
            label.translatesAutoresizingMaskIntoConstraints = false
            label.isAccessibilityElement = false
            addSubview(label)
        }
        elapsedLabel.text = "00:00"
        durationLabel.text = "00:00"
        elapsedLabel.textAlignment = .left
        durationLabel.textAlignment = .right

        NSLayoutConstraint.activate([
            trackArea.topAnchor.constraint(equalTo: topAnchor),
            trackArea.leadingAnchor.constraint(equalTo: leadingAnchor),
            trackArea.trailingAnchor.constraint(equalTo: trailingAnchor),
            trackArea.heightAnchor.constraint(equalToConstant: 12),

            elapsedLabel.topAnchor.constraint(equalTo: trackArea.bottomAnchor, constant: 6),
            elapsedLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            elapsedLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
            durationLabel.topAnchor.constraint(equalTo: trackArea.bottomAnchor, constant: 6),
            durationLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            durationLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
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

    /// 由 VC 刷新：非拖动状态下的进度。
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
        let thumbSize: CGFloat = 12
        thumb.frame = CGRect(
            x: trackInset + playedWidth - thumbSize / 2,
            y: (area.height - thumbSize) / 2,
            width: thumbSize,
            height: thumbSize
        )
    }

    /// 触摸点 → 0…1（以 trackArea 的轨道两端为界）。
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

// MARK: - 详情卡

/// 详情卡：画面下方 12、圆角 24、次级面、内边距 16。
///
/// 内容：标题 20 Bold 最多 2 行 → 6pt → 元数据 → 10pt → UP 行 → 14pt →
/// 进度条（4pt 轨道 + 12 滑块 + 6pt 两端时间）→ 12pt → 5 键控制行（高 52）。
@MainActor
final class PlayerDetailCardView: UIView {

    var onToggleFollow: (() -> Void)?
    var onPlayPause: (() -> Void)?
    var onSeekBackward: (() -> Void)?
    var onSeekForward: (() -> Void)?
    var onFullscreen: (() -> Void)?
    var onCastTouch: (() -> Void)?

    let progressView = PlayerDetailProgressView()

    private let contentStack = UIStackView()
    private let titleLabel = UILabel()
    private let statsContainer = UIView()
    private let ownerContainer = UIView()
    private let progressContainer = UIStackView()
    private let skeletonStack = UIStackView()
    private let controlRow = UIStackView()

    private let routePicker = AVRoutePickerView()
    private let backButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)
    private let fullscreenButton = UIButton(type: .system)

    private var statsSignature = ""
    private var ownerSignature = ""
    private var isPlayingState = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.surface2
        layer.cornerRadius = 24
        layer.cornerCurve = .continuous

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])

        buildSkeleton()
        buildTitle()
        buildOwnerAndStats()
        buildProgress()
        buildControlRow()

        contentStack.addArrangedSubview(skeletonStack)
        contentStack.addArrangedSubview(titleLabel)
        contentStack.addArrangedSubview(statsContainer)
        contentStack.addArrangedSubview(ownerContainer)
        contentStack.addArrangedSubview(progressContainer)
        contentStack.addArrangedSubview(controlRow)

        contentStack.setCustomSpacing(12, after: skeletonStack)
        contentStack.setCustomSpacing(6, after: titleLabel)
        contentStack.setCustomSpacing(10, after: statsContainer)
        contentStack.setCustomSpacing(14, after: ownerContainer)
        contentStack.setCustomSpacing(12, after: progressContainer)

        // 初始为加载态。
        applyLoading(true)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 构建

    private func buildSkeleton() {
        skeletonStack.axis = .vertical
        skeletonStack.alignment = .leading
        skeletonStack.spacing = 12

        let titleBar = SkeletonBarView(width: 210, height: 20)
        let metaBar = SkeletonBarView(width: 168, height: 14)

        let ownerRow = UIStackView()
        ownerRow.axis = .horizontal
        ownerRow.alignment = .center
        ownerRow.spacing = 10
        let circle = SkeletonBlockView(cornerRadius: 18)
        circle.widthAnchor.constraint(equalToConstant: 36).isActive = true
        circle.heightAnchor.constraint(equalToConstant: 36).isActive = true
        let nameBar = SkeletonBarView(width: 108, height: 14)
        ownerRow.addArrangedSubview(circle)
        ownerRow.addArrangedSubview(nameBar)

        skeletonStack.addArrangedSubview(titleBar)
        skeletonStack.addArrangedSubview(metaBar)
        skeletonStack.addArrangedSubview(ownerRow)
    }

    private func buildTitle() {
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.textAlignment = .left
        titleLabel.font = AppleUI.font(AppleUI.Typeface.sectionTitle)
        titleLabel.textColor = AppleUI.Role.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
    }

    private func buildOwnerAndStats() {
        statsContainer.translatesAutoresizingMaskIntoConstraints = false
        ownerContainer.translatesAutoresizingMaskIntoConstraints = false
    }

    private func buildProgress() {
        progressContainer.axis = .vertical
        progressContainer.alignment = .fill
        progressContainer.spacing = 0
        progressContainer.translatesAutoresizingMaskIntoConstraints = false
        progressContainer.addArrangedSubview(progressView)
    }

    private func buildControlRow() {
        controlRow.axis = .horizontal
        controlRow.alignment = .center
        controlRow.distribution = .equalSpacing
        controlRow.translatesAutoresizingMaskIntoConstraints = false

        // 投屏：系统 AVRoutePickerView（44 圆形次级按钮面）。
        routePicker.translatesAutoresizingMaskIntoConstraints = false
        routePicker.prioritizesVideoDevices = true
        routePicker.tintColor = AppleUI.Role.textPrimary
        routePicker.activeTintColor = AppleUI.Role.brand
        routePicker.backgroundColor = AppleUI.Role.surface3
        routePicker.layer.cornerRadius = 22
        routePicker.layer.cornerCurve = .continuous
        routePicker.clipsToBounds = true
        routePicker.isUserInteractionEnabled = true
        routePicker.accessibilityLabel = "投屏"
        routePicker.delegate = self
        routePicker.widthAnchor.constraint(equalToConstant: 44).isActive = true
        routePicker.heightAnchor.constraint(equalToConstant: 44).isActive = true

        configureCircleButton(
            backButton,
            symbol: "gobackward.10",
            size: 44,
            background: AppleUI.Role.surface3,
            tint: AppleUI.Role.textPrimary,
            accessibilityLabel: "后退 10 秒"
        )
        backButton.addAction(UIAction { [weak self] _ in self?.onSeekBackward?() }, for: .touchUpInside)

        configureCircleButton(
            playButton,
            symbol: "play.fill",
            size: 52,
            background: AppleUI.Role.brand,
            tint: AppleUI.Role.onBrand,
            accessibilityLabel: "播放"
        )
        playButton.addAction(UIAction { [weak self] _ in self?.onPlayPause?() }, for: .touchUpInside)

        configureCircleButton(
            forwardButton,
            symbol: "goforward.10",
            size: 44,
            background: AppleUI.Role.surface3,
            tint: AppleUI.Role.textPrimary,
            accessibilityLabel: "前进 10 秒"
        )
        forwardButton.addAction(UIAction { [weak self] _ in self?.onSeekForward?() }, for: .touchUpInside)

        configureCircleButton(
            fullscreenButton,
            symbol: "arrow.up.left.and.arrow.down.right",
            size: 44,
            background: AppleUI.Role.surface3,
            tint: AppleUI.Role.textPrimary,
            accessibilityLabel: "全屏"
        )
        fullscreenButton.addAction(UIAction { [weak self] _ in self?.onFullscreen?() }, for: .touchUpInside)

        for item in [routePicker, backButton, playButton, forwardButton, fullscreenButton] {
            controlRow.addArrangedSubview(item)
        }
        controlRow.heightAnchor.constraint(equalToConstant: 52).isActive = true
    }

    private func configureCircleButton(
        _ button: UIButton,
        symbol: String,
        size: CGFloat,
        background: UIColor,
        tint: UIColor,
        accessibilityLabel: String
    ) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setImage(UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        ), for: .normal)
        button.tintColor = tint
        button.backgroundColor = background
        button.layer.cornerRadius = size / 2
        button.layer.cornerCurve = .continuous
        button.clipsToBounds = true
        button.widthAnchor.constraint(equalToConstant: size).isActive = true
        button.heightAnchor.constraint(equalToConstant: size).isActive = true
        button.accessibilityLabel = accessibilityLabel
        button.accessibilityTraits = .button
        button.applyPlainPressFeedback()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 系统路由控件的内部按钮带自己的无障碍标签（AirPlay），统一成「投屏」。
        if let button = Self.button(in: routePicker) {
            button.accessibilityLabel = "投屏"
        }
    }

    private static func button(in view: UIView) -> UIButton? {
        if let button = view as? UIButton { return button }
        for sub in view.subviews {
            if let found = button(in: sub) { return found }
        }
        return nil
    }

    // MARK: 配置

    /// 刷新详情卡内容（数据不变时不重建子行）。
    func configure(
        title: String,
        upName: String,
        viewCount: Int,
        danmakuCount: Int,
        dateText: String,
        avatarURL: URL?,
        ownerName: String,
        followed: Bool,
        loading: Bool,
        controlsEnabled: Bool,
        isPlaying: Bool
    ) {
        titleLabel.text = title

        let newStatsSignature = "\(upName)|\(viewCount)|\(danmakuCount)|\(dateText)"
        if newStatsSignature != statsSignature {
            statsSignature = newStatsSignature
            replaceContent(of: statsContainer, with: PlayerDetailStatsRow(
                upName: upName,
                viewCount: viewCount,
                danmakuCount: danmakuCount,
                dateText: dateText
            ))
        }

        let newOwnerSignature = "\(avatarURL?.absoluteString ?? "")|\(ownerName)|\(followed)"
        if newOwnerSignature != ownerSignature {
            ownerSignature = newOwnerSignature
            let row = PlayerDetailOwnerRow(avatarURL: avatarURL, name: ownerName, followed: followed)
            row.onToggleFollow = { [weak self] in self?.onToggleFollow?() }
            replaceContent(of: ownerContainer, with: row)
        }

        applyLoading(loading)
        setControlsEnabled(controlsEnabled)
        setPlaying(isPlaying)
    }

    private func replaceContent(of container: UIView, with view: UIView) {
        container.subviews.forEach { $0.removeFromSuperview() }
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
    }

    private func applyLoading(_ loading: Bool) {
        skeletonStack.isHidden = !loading
        titleLabel.isHidden = loading
        statsContainer.isHidden = loading
        ownerContainer.isHidden = loading
        progressContainer.isHidden = loading
    }

    func setControlsEnabled(_ enabled: Bool) {
        controlRow.alpha = enabled ? 1 : 0.4
        controlRow.isUserInteractionEnabled = enabled
    }

    func setPlaying(_ playing: Bool) {
        guard playing != isPlayingState || playButton.currentImage == nil else { return }
        isPlayingState = playing
        playButton.setImage(UIImage(
            systemName: playing ? "pause.fill" : "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        ), for: .normal)
        playButton.accessibilityLabel = playing ? "暂停" : "播放"
    }

    func updateProgress(elapsed: Double, duration: Double, scrubbing: Bool) {
        progressView.update(elapsed: elapsed, duration: duration, scrubbing: scrubbing)
    }

    var routePickerView: AVRoutePickerView { routePicker }
}

// MARK: - 投屏

extension PlayerDetailCardView: AVRoutePickerViewDelegate {
    /// 路由选择器弹出前先暂停画面（不遮挡播放画面）。
    func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {
        onCastTouch?()
    }
}
