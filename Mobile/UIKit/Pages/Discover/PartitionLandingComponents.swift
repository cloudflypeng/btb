import UIKit

// MARK: - 封面渐变蒙层（Bili.coverScrim 的 UIKit 版）

/// 封面底部 30pt 渐变：上透明、下黑 55%。
final class PartitionLandingScrimView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        guard let gradient = layer as? CAGradientLayer else { return }
        gradient.colors = [
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.withAlphaComponent(0.55).cgColor,
        ]
        gradient.locations = [0, 1]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 封面可点容器（BtbPressableStyle 的 UIKit 版）

/// 封面按压：透明度 0.94、轻微缩放 0.97 + 一次 light 触感；子视图不抢触摸。
final class PartitionLandingCoverControl: UIControl {
    var onTap: (() -> Void)?
    private var hapticFired = false

    init(onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleTap() {
        onTap?()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }

    override var isHighlighted: Bool {
        didSet {
            let pressed = isHighlighted
            let reduce = UIAccessibility.isReduceMotionEnabled
            if pressed, !hapticFired {
                hapticFired = true
                MobileHaptics.light()
            } else if !pressed {
                hapticFired = false
            }
            UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.alpha = pressed ? 0.94 : 1
                self.transform = pressed && !reduce ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }
}

// MARK: - 双列网格卡（BiliGridCard 的 UIKit 版）

/// 分区落地页双列网格卡：封面 179:110 圆角 6（底部 30 蒙层：播放/弹幕 + 右下时长）、
/// 标题 gridTitle 两行（38 高）、元信息行 22 高（人形 + UP 名 + 更多省略号）。
final class PartitionLandingGridCardView: UIView {
    init(video: VideoItem, onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let cover = PartitionLandingCoverControl(onTap: onTap)
        cover.backgroundColor = BiliUI.canvasAlt
        cover.layer.cornerRadius = 6
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        addSubview(cover)

        let image = RemoteImageView()
        image.placeholderIcon = nil
        image.setImage(url: video.coverURL)
        cover.addFilling(image)

        let scrim = PartitionLandingScrimView()
        cover.addSubview(scrim)

        let playIcon = UIImageView(image: UIImage(
            systemName: "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        ))
        playIcon.tintColor = BiliUI.overlayText
        playIcon.contentMode = .scaleAspectFit
        let viewLabel = UILabel.bili(video.viewText, .badge, color: BiliUI.overlayText, numeric: true)

        let playStat = UIStackView(arrangedSubviews: [playIcon, viewLabel])
        playStat.axis = .horizontal
        playStat.alignment = .center
        playStat.spacing = 3

        let danmakuIcon = DiscoverDanmakuIconView()
        danmakuIcon.tintColor = BiliUI.overlayText
        danmakuIcon.backgroundColor = .clear
        NSLayoutConstraint.activate([
            danmakuIcon.widthAnchor.constraint(equalToConstant: 12),
            danmakuIcon.heightAnchor.constraint(equalToConstant: 12),
        ])
        let danmakuLabel = UILabel.bili(video.danmakuText, .badge, color: BiliUI.overlayText, numeric: true)
        let danmakuStat = UIStackView(arrangedSubviews: [danmakuIcon, danmakuLabel])
        danmakuStat.axis = .horizontal
        danmakuStat.alignment = .center
        danmakuStat.spacing = 3

        let statsStack = UIStackView(arrangedSubviews: [playStat, danmakuStat])
        statsStack.axis = .horizontal
        statsStack.alignment = .center
        statsStack.spacing = 6

        let bottomRow = UIStackView(arrangedSubviews: [statsStack])
        bottomRow.axis = .horizontal
        bottomRow.alignment = .center
        bottomRow.spacing = 0
        if !video.durationText.isEmpty {
            let durationLabel = UILabel.bili(video.durationText, .badge, color: BiliUI.overlayText, numeric: true)
            durationLabel.setContentHuggingPriority(.required, for: .horizontal)
            durationLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            let spacer = UIView()
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            bottomRow.addArrangedSubview(spacer)
            bottomRow.addArrangedSubview(durationLabel)
        }
        bottomRow.translatesAutoresizingMaskIntoConstraints = false
        bottomRow.isUserInteractionEnabled = false
        for sub in [scrim, bottomRow] {
            cover.addSubview(sub)
        }

        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 110.0 / 179.0),

            scrim.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            scrim.bottomAnchor.constraint(equalTo: cover.bottomAnchor),
            scrim.heightAnchor.constraint(equalToConstant: 30),

            bottomRow.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 6),
            bottomRow.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -6),
            bottomRow.bottomAnchor.constraint(equalTo: cover.bottomAnchor),
            bottomRow.heightAnchor.constraint(equalToConstant: 30),
        ])

        // 标题：固定 38 高，单行时顶部对齐。
        let titleHost = UIView()
        titleHost.translatesAutoresizingMaskIntoConstraints = false
        let titleLabel = UILabel.bili(video.title, .gridTitle, color: BiliUI.ink, lines: 2)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleHost.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: titleHost.topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: titleHost.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: titleHost.trailingAnchor),
            titleHost.heightAnchor.constraint(equalToConstant: 38),
        ])
        addSubview(titleHost)

        // 元信息行：高 22。
        let metaHost = UIView()
        metaHost.translatesAutoresizingMaskIntoConstraints = false
        let person = UIImageView(image: UIImage(
            systemName: "person",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .regular)
        ))
        person.tintColor = BiliUI.ink3
        person.contentMode = .scaleAspectFit
        let ownerLabel = UILabel.bili(video.ownerName, .meta, color: BiliUI.ink3)
        ownerLabel.lineBreakMode = .byTruncatingTail
        ownerLabel.bindProfile(mid: video.ownerMid, name: video.ownerName, avatarURL: video.ownerFaceURL, bvid: video.bvid)
        let metaStack = UIStackView(arrangedSubviews: [person, ownerLabel, UIView()])
        metaStack.axis = .horizontal
        metaStack.alignment = .center
        metaStack.spacing = 3
        metaStack.translatesAutoresizingMaskIntoConstraints = false
        metaHost.addSubview(metaStack)
        NSLayoutConstraint.activate([
            metaStack.leadingAnchor.constraint(equalTo: metaHost.leadingAnchor),
            metaStack.trailingAnchor.constraint(equalTo: metaHost.trailingAnchor, constant: -20),
            metaStack.centerYAnchor.constraint(equalTo: metaHost.centerYAnchor),
            metaHost.heightAnchor.constraint(equalToConstant: 22),
        ])
        addSubview(metaHost)

        NSLayoutConstraint.activate([
            titleHost.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 7),
            titleHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            metaHost.topAnchor.constraint(equalTo: titleHost.bottomAnchor),
            metaHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            metaHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            metaHost.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        // 「更多」省略号：视觉上与源一致（源里是空动作按钮，不抢点击）。
        let ellipsis = UIImageView(image: UIImage(
            systemName: "ellipsis",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        ))
        ellipsis.tintColor = BiliUI.ink3
        ellipsis.contentMode = .center
        ellipsis.translatesAutoresizingMaskIntoConstraints = false
        ellipsis.isUserInteractionEnabled = false
        addSubview(ellipsis)
        NSLayoutConstraint.activate([
            ellipsis.widthAnchor.constraint(equalToConstant: 44),
            ellipsis.heightAnchor.constraint(equalToConstant: 44),
            ellipsis.centerXAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            ellipsis.centerYAnchor.constraint(equalTo: bottomAnchor, constant: -11),
        ])

        cover.isAccessibilityElement = true
        cover.accessibilityLabel = "封面：\(video.title)，\(video.ownerName)，播放量 \(video.viewText)"
        cover.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 网格骨架格

/// 双列网格骨架：封面块（179:110 圆角 6）+ 14 高标题条 + 80×12 副行条。
final class PartitionLandingGridSkeletonView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let cover = SkeletonBlockView(cornerRadius: 6)
        let bar1 = SkeletonBarView(height: 14)
        let bar2 = SkeletonBarView(width: 80, height: 12)
        let stack = UIStackView(arrangedSubviews: [cover, bar1, bar2])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 110.0 / 179.0),
        ])
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 「关于该分区」弹层（sheet, medium detent）

/// 分区落地页「更多」弹层：导航标题「关于该分区」+ 小节标题 + 分区名。
final class PartitionLandingAboutViewController: UIViewController {
    private let partition: LandingPartition

    init(partition: LandingPartition) {
        self.partition = partition
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas
        navigationItem.title = LandingCopy.aboutPartitionTitle
        navigationItem.largeTitleDisplayMode = .never

        let titleLabel = UILabel.bili(LandingCopy.aboutPartitionTitle, .section, color: BiliUI.ink)
        let nameLabel = UILabel.bili(partition.name, .body, color: BiliUI.ink2)
        let stack = UIStackView(arrangedSubviews: [titleLabel, nameLabel])
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),
        ])
    }
}
