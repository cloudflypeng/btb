import UIKit

// MARK: - App 标志

/// 启动页与登录门槛用的 App 图标（`AppMark.png`，找不到就画一个圆角方块）。
final class AppMarkView: UIView {
    init(size: CGFloat = 28) {
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = size * 0.24
        layer.cornerCurve = .continuous
        clipsToBounds = true
        backgroundColor = UIColor(hex: 0xFF0033)
        if let image = Self.appIcon {
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            addFilling(imageView)
        } else {
            let icon = UIImageView(image: UIImage(systemName: "play.fill"))
            icon.tintColor = .white
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            addSubview(icon)
            NSLayoutConstraint.activate([
                icon.centerXAnchor.constraint(equalTo: centerXAnchor, constant: size * 0.02),
                icon.centerYAnchor.constraint(equalTo: centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: size * 0.42),
                icon.heightAnchor.constraint(equalToConstant: size * 0.42),
            ])
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static let appIcon: UIImage? = {
        if let url = Bundle.main.url(forResource: "AppMark", withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        return UIImage(named: "AppMark")
    }()
}

// MARK: - 远程图片

/// 远程图片视图：走 `BtbImageCache`（内存 LRU + 磁盘缓存 + 降采样），
/// 载入中显示底色与占位图标，失败显示 `wifi.exclamationmark`。
@MainActor
final class RemoteImageView: UIView {
    private let imageView = UIImageView()
    private let placeholderView = UIImageView()
    private var loadTask: Task<Void, Never>?
    private var currentURL: URL?
    private var loadedPixels: Int = -1
    private var requestWidth: CGFloat = 0

    var placeholderIcon: String? = "play.rectangle" {
        didSet { placeholderView.image = placeholderIcon.flatMap { UIImage(systemName: $0) } }
    }
    /// 固定图片像素宽（给定时不按视图宽度算）。
    var fixedPixels: Int?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        backgroundColor = BiliUI.canvasAlt

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        placeholderView.tintColor = BiliUI.ink3
        placeholderView.contentMode = .scaleAspectFit
        placeholderView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(placeholderView)
        NSLayoutConstraint.activate([
            placeholderView.centerXAnchor.constraint(equalTo: centerXAnchor),
            placeholderView.centerYAnchor.constraint(equalTo: centerYAnchor),
            placeholderView.widthAnchor.constraint(equalToConstant: 24),
            placeholderView.heightAnchor.constraint(equalToConstant: 24),
        ])
        placeholderView.image = UIImage(systemName: "play.rectangle")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 设置要显示的图片。`pixels` 为 0 时按视图宽度 × 屏幕倍率算（布局后才知道宽度）。
    func setImage(url: URL?, pixels: Int = 0) {
        if url == currentURL, pixels == loadedPixels, pixels > 0 { return }
        currentURL = url
        loadedPixels = pixels
        loadTask?.cancel()
        loadTask = nil
        imageView.image = nil
        placeholderView.isHidden = url == nil
        guard let url else { return }
        if pixels > 0 {
            load(url: url, pixels: pixels)
        } else {
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard fixedPixels == nil, loadedPixels == 0, let url = currentURL, bounds.width > 0 else { return }
        let pixels = Int((bounds.width * (window?.screen.scale ?? UIScreen.main.scale)).rounded(.up))
        loadedPixels = pixels
        load(url: url, pixels: pixels)
    }

    private func load(url: URL, pixels: Int) {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            let image = await BtbImageCache.shared.load(url, pixels: pixels)
            guard let self, !Task.isCancelled else { return }
            if let image {
                self.imageView.image = image
                self.placeholderView.isHidden = true
                UIView.animate(withDuration: 0.2) { self.imageView.alpha = 1 }
            } else {
                self.placeholderView.image = UIImage(systemName: "wifi.exclamationmark")
                self.placeholderView.isHidden = false
            }
        }
    }
}

/// 圆形头像。
final class AvatarImageView: UIView {
    private let imageView = RemoteImageView()
    private let fallback = UIImageView(image: UIImage(systemName: "person"))

    init(url: URL?, size: CGFloat) {
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = size / 2
        clipsToBounds = true
        backgroundColor = AppleUI.cardInset

        imageView.placeholderIcon = "person.crop.circle.fill"
        imageView.backgroundColor = .clear
        addFilling(imageView)
        imageView.setImage(url: url)

        fallback.tintColor = AppleUI.label3
        fallback.contentMode = .scaleAspectFit
        fallback.translatesAutoresizingMaskIntoConstraints = false
        addSubview(fallback)
        NSLayoutConstraint.activate([
            fallback.centerXAnchor.constraint(equalTo: centerXAnchor),
            fallback.centerYAnchor.constraint(equalTo: centerYAnchor),
            fallback.widthAnchor.constraint(equalToConstant: size * 0.5),
            fallback.heightAnchor.constraint(equalToConstant: size * 0.5),
        ])
        fallback.isHidden = url != nil

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
        ])

        layer.borderWidth = 0.5
        layer.borderColor = AppleUI.sep.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 换头像（账号切换时用）。
    func setImage(url: URL?) {
        imageView.setImage(url: url)
        fallback.isHidden = url != nil
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        layer.borderColor = AppleUI.sep.cgColor
    }
}

// MARK: - 骨架

/// 加载骨架条（圆角 = 高度一半）。
final class SkeletonBarView: UIView {
    init(width: CGFloat? = nil, height: CGFloat) {
        super.init(frame: CGRect(x: 0, y: 0, width: width ?? 0, height: height))
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.skeletonFill
        layer.cornerRadius = height / 2
        layer.cornerCurve = .continuous
        isUserInteractionEnabled = false
        if let width { widthAnchor.constraint(equalToConstant: width).isActive = true }
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        startPulse()
    }

    private func startPulse() {
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else {
            layer.removeAnimation(forKey: "pulse")
            alpha = 1
            return
        }
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1
        anim.toValue = 0.45
        anim.duration = 1.0
        anim.autoreverses = true
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "pulse")
    }
}

/// 骨架块的圆角矩形（封面占位）。
final class SkeletonBlockView: UIView {
    init(cornerRadius: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.skeletonFill
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1
        anim.toValue = 0.45
        anim.duration = 1.0
        anim.autoreverses = true
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "pulse")
    }
}

// MARK: - 失败态

/// 「重试」文字按钮（粉）：点一下后立即禁用 1 秒防连点。
final class RetryTextButton: UIButton {
    private let onRetry: () -> Void
    private let label = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var locked = false

    init(font: UIFont, minHeight: CGFloat = 32, onRetry: @escaping () -> Void) {
        self.onRetry = onRetry
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        label.text = MobileWaitCopy.errorAction
        label.font = font
        label.textColor = BiliUI.pink
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        spinner.color = BiliUI.pink
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: minHeight),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        addTarget(self, action: #selector(tap), for: .touchUpInside)
        accessibilityLabel = MobileWaitCopy.errorAction
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tap() {
        guard !locked else { return }
        locked = true
        label.isHidden = true
        spinner.startAnimating()
        onRetry()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(MobileWaitState.retryLockout * 1_000_000_000))
            guard let self else { return }
            self.locked = false
            self.spinner.stopAnimating()
            self.label.isHidden = false
        }
    }
}

/// 全局失败态：wifi.exclamationmark 28 + 「加载失败，请重试」+ 重试。
final class FailureStateView: UIView {
    init(onRetry: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let icon = UIImageView(image: UIImage(systemName: "wifi.exclamationmark"))
        icon.tintColor = BiliUI.ink3
        icon.contentMode = .scaleAspectFit
        let label = UILabel(text: MobileWaitCopy.errorTitle, font: AppleUI.font(size: 15, weight: .regular), color: BiliUI.ink2, lines: 0, alignment: .center)
        let retry = RetryTextButton(font: AppleUI.font(size: 13, weight: .regular), minHeight: 32, onRetry: onRetry)
        let stack = UIStackView(arrangedSubviews: [icon, label, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            icon.widthAnchor.constraint(equalToConstant: 32),
            icon.heightAnchor.constraint(equalToConstant: 30),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 已有旧数据时的失败轻提示（一条，不遮住内容）。
final class FailureBannerView: UIView {
    init(onRetry: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.canvasAlt
        let icon = UIImageView(image: UIImage(systemName: "wifi.exclamationmark"))
        icon.tintColor = BiliUI.ink3
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 14).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 14).isActive = true
        let label = UILabel(text: MobileWaitCopy.errorTitle, font: AppleUI.font(size: 12, weight: .regular), color: BiliUI.ink2)
        let retry = RetryTextButton(font: AppleUI.font(size: 12, weight: .regular), minHeight: 28, onRetry: onRetry)
        let stack = UIStackView(arrangedSubviews: [icon, label, UIView(), retry])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 36),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 封面 / 视频区加载失败（黑底白字，用于播放页视频区）。
final class VideoFailureStateView: UIView {
    init(onRetry: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let icon = UIImageView(image: UIImage(systemName: "exclamationmark.triangle"))
        icon.tintColor = UIColor.white.withAlphaComponent(0.7)
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 34),
            icon.heightAnchor.constraint(equalToConstant: 32),
        ])
        let label = UILabel(text: MobileWaitCopy.errorTitle, font: AppleUI.font(size: 15, weight: .regular), color: .white, alignment: .center)
        let button = UIButton(type: .system)
        button.setTitle(MobileWaitCopy.errorAction, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = AppleUI.font(size: 13, weight: .regular)
        button.layer.cornerRadius = 16
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.9).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 80),
            button.heightAnchor.constraint(equalToConstant: 32),
        ])
        button.addAction(UIAction { _ in onRetry() }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [icon, label, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 等宽数字与格式

extension UILabel {
    /// 用 Apple 字阶 + 等宽数字的文本质感。
    static func apple(_ text: String? = nil, _ spec: AppleUI.TypeSpec, color: UIColor, lines: Int = 1, alignment: NSTextAlignment = .left, numeric: Bool = false) -> UILabel {
        UILabel(text: text, font: AppleUI.font(spec, numeric: numeric), color: color, lines: lines, alignment: alignment)
    }
}

// MARK: - 信息流卡片通用组件（动态 / 动态详情 / 消息列表共用）
//
// 卡片语言与首页、播放页一致：只用 `AppleUI.Role` 颜色、`AppleUI.Semantic` /
// `AppleUI.Typeface` 字体、`AppleUI.Metric` 间距；封面圆角 12 continuous、无阴影、
// 无自定义卡片底色；图标按钮命中区 ≥ 44。

/// 1pt 发丝线（`AppleUI.Role.hairline`），宽度由约束决定。
final class FeedHairlineView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.hairline
        isUserInteractionEnabled = false
        heightAnchor.constraint(equalToConstant: 1).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 16:9 封面：圆角 12 continuous + 右下时长角标（复用 `ShelfDurationBadgeView`）。
final class FeedCoverView: UIView {
    init(url: URL?, durationText: String? = nil, placeholderIcon: String = "play.rectangle") {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = AppleUI.Role.surface3
        layer.cornerRadius = AppleUI.Metric.coverRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let image = RemoteImageView()
        image.placeholderIcon = placeholderIcon
        image.backgroundColor = .clear
        image.setImage(url: url)
        addFilling(image)

        if let durationText, !durationText.isEmpty {
            let badge = ShelfDurationBadgeView(text: durationText)
            addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
                badge.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            ])
        }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalTo: widthAnchor, multiplier: 9.0 / 16.0),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 图标动作按钮：图标 16 + 可选数字；命中区 ≥ 44；按下 0.7 alpha + light 触感。
final class FeedIconButton: UIControl {
    private let iconView = UIImageView()
    private let label = UILabel()
    private let stack = UIStackView()
    var onTap: (() -> Void)?

    init(symbol: String, text: String? = nil, tint: UIColor, onTap: (() -> Void)? = nil) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false
        iconView.tintColor = tint
        iconView.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        )

        label.font = AppleUI.font(AppleUI.Typeface.caption, numeric: true)
        label.textColor = tint
        label.text = text
        label.isUserInteractionEnabled = false
        label.isHidden = (text ?? "").isEmpty

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),
            heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
        ])

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        addTarget(self, action: #selector(handleDown), for: .touchDown)
        addTarget(self, action: #selector(handleUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 视觉间距按规格收紧（图标 16 + 间距 22），命中区仍保持 44 高、横向向外扩 11pt。
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let expanded = bounds.insetBy(dx: -11, dy: 0)
        return expanded.contains(point)
    }

    func setSymbol(_ symbol: String) {
        iconView.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        )
    }

    func setText(_ text: String?) {
        label.text = text
        label.isHidden = (text ?? "").isEmpty
    }

    func setTint(_ color: UIColor) {
        iconView.tintColor = color
        label.textColor = color
    }

    @objc private func handleTap() { onTap?() }

    @objc private func handleDown() {
        MobileHaptics.light()
        UIView.animate(withDuration: 0.1, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.alpha = 0.7
        }
    }

    @objc private func handleUp() {
        UIView.animate(withDuration: 0.16, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.alpha = 1
        }
    }
}

/// 省略号按钮：ellipsis 16 三级文字色，命中区 44（菜单由调用方给）。
final class FeedEllipsisButton: UIButton {
    init(menu: UIMenu? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        showsMenuAsPrimaryAction = true
        self.menu = menu
        setImage(
            UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)),
            for: .normal
        )
        tintColor = AppleUI.Role.textTertiary
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
            heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
        ])
        accessibilityLabel = "更多操作"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 卡片头行：36 圆头像 + 昵称 15 Semibold + 13 灰时间行 + 右侧可选控件。
final class FeedAuthorHeaderView: UIView {
    private let avatar: AvatarImageView

    init(
        avatarURL: URL?,
        name: String,
        metaText: String,
        badge: UIView? = nil,
        trailing: UIView? = nil,
        onTapAuthor: (() -> Void)? = nil
    ) {
        avatar = AvatarImageView(url: avatarURL, size: 36)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        addFilling(row)

        let avatarHost: UIView
        if let onTapAuthor {
            let control = FeedTapControl(onTap: onTapAuthor)
            control.addFilling(avatar)
            control.isAccessibilityElement = true
            control.accessibilityLabel = name
            control.accessibilityTraits = .button
            avatarHost = control
        } else {
            avatarHost = avatar
        }
        avatarHost.setContentHuggingPriority(.required, for: .horizontal)
        avatarHost.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.addArrangedSubview(avatarHost)

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 2
        info.translatesAutoresizingMaskIntoConstraints = false
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)
        info.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let nameRow = UIStackView()
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 6
        nameRow.translatesAutoresizingMaskIntoConstraints = false
        let nameLabel = UILabel(
            text: name,
            font: AppleUI.semanticFont(.subheadline, weight: .semibold),
            color: AppleUI.Role.textPrimary
        )
        nameLabel.lineBreakMode = .byTruncatingTail
        nameRow.addArrangedSubview(nameLabel)
        if let badge {
            nameRow.addArrangedSubview(badge)
        }
        info.addArrangedSubview(nameRow)

        if !metaText.isEmpty {
            let meta = UILabel(
                text: metaText,
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textSecondary
            )
            meta.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(meta)
        }
        row.addArrangedSubview(info)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        if let trailing {
            trailing.setContentHuggingPriority(.required, for: .horizontal)
            trailing.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(trailing)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 整块可点、按下 0.7 alpha + light 触感的容器（子视图不抢触摸）。
final class FeedTapControl: UIControl {
    var onTap: (() -> Void)?

    init(onTap: (() -> Void)? = nil) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        addTarget(self, action: #selector(handleDown), for: .touchDown)
        addTarget(self, action: #selector(handleUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }

    @objc private func handleTap() { onTap?() }

    @objc private func handleDown() {
        MobileHaptics.light()
        UIView.animate(withDuration: 0.1, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.alpha = 0.7
        }
    }

    @objc private func handleUp() {
        UIView.animate(withDuration: 0.16, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.alpha = 1
        }
    }
}

extension UIView {
    /// 在本视图上盖一层整块可点的控件，返回容器（尺寸由本视图决定）。
    ///
    /// 封面这类展示视图本身 `isUserInteractionEnabled == false`，
    /// 直接往里加控件点不到，所以统一走这层容器。
    func feedTappable(_ control: UIView) -> UIView {
        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false
        host.addFilling(self)
        host.addFilling(control)
        return host
    }
}

// MARK: - 嵌套横向滚动

extension UIView {
    /// 向上找到最外层的滚动视图（首页列表 / 详情页滚动容器）。
    var outermostScrollView: UIScrollView? {
        var view: UIView? = self
        var found: UIScrollView? = nil
        while let current = view {
            if let scroll = current as? UIScrollView { found = scroll }
            view = current.superview
        }
        return found
    }
}

extension UIScrollView {
    /// 横向内容用：在外层纵向滚动里，内层横滑开始时让外层不要抢手势。
    ///
    /// UIScrollView 的 pan 识别器不允许换 delegate（UIKit 会抛异常），
    /// 所以改用 `require(toFail:)`：外层等内层先失败，内层横滑一旦开始，外层就不再参与。
    func yieldHorizontalGestureToInnerScroll() {
        guard let outer = outermostScrollView, outer !== self else { return }
        outer.panGestureRecognizer.require(toFail: panGestureRecognizer)
    }
}
