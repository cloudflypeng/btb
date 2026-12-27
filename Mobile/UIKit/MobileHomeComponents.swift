import UIKit

// MARK: - 可点卡片基类

/// 整块可点的卡片 / 行：按下时 0.85 透明（与 SwiftUI `.plain` 一致）。
/// `hitTest` 固定返回自己，子视图（图片、标签）不抢触摸。
class HomeActionControl: UIControl {
    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        return bounds.contains(point) ? self : nil
    }

    override var isHighlighted: Bool {
        didSet {
            let target: CGFloat = isHighlighted ? 0.85 : 1
            if alpha != target {
                UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                    self.alpha = target
                }
            }
        }
    }

    func onTap(_ action: @escaping () -> Void) {
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }
}

// MARK: - 封面角标

/// 时长角标：封面右下角，内缩 8，黑 55%、白字 12 semibold 等宽、圆角 4、内距 4/1。

final class HomeDurationBadgeView: UIView {
    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.55)
        layer.cornerRadius = 4
        layer.cornerCurve = .continuous
        let label = UILabel(
            text: text,
            font: UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            color: .white
        )
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "时长 \(text)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 序号徽章：封面左上角，内缩 8，24×24、圆角 6、白字 12 bold 等宽。
/// 1 粉 #FB7299 / 2 橙 #FB8F3C / 3+ 蓝 #3B9CFF。

final class HomeLargeVideoCardView: HomeActionControl {
    init(entry: MobileHomeEntry, onTap: @escaping () -> Void) {
        super.init(frame: .zero)

        let cover = UIView()
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.isUserInteractionEnabled = false
        cover.layer.cornerRadius = AppleUI.Radius.card
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        let image = RemoteImageView()
        image.setImage(url: entry.video.coverURL)
        cover.addFilling(image)

        let duration = MobileFormat.durationText(entry.video.durationText)
        if !duration.isEmpty {
            let badge = HomeDurationBadgeView(text: duration)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -8),
                badge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -8),
            ])
        }
        if let rank = entry.rank {
            let badge = ShelfRankBadgeView(rank: rank, size: 24)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 8),
                badge.topAnchor.constraint(equalTo: cover.topAnchor, constant: 8),
            ])
        }
        addSubview(cover)

        let title = UILabel(
            text: entry.video.title,
            font: AppleUI.font(AppleUI.Typeface.cardTitle),
            color: AppleUI.label,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail
        title.isUserInteractionEnabled = false

        let subtitle = UILabel(
            text: entry.subtitle,
            font: AppleUI.font(AppleUI.Typeface.caption, numeric: true),
            color: AppleUI.label2
        )
        subtitle.lineBreakMode = .byTruncatingTail
        subtitle.bindProfile(mid: entry.video.ownerMid, name: entry.video.ownerName, avatarURL: entry.video.ownerFaceURL, bvid: entry.video.bvid)

        addSubview(title)
        addSubview(subtitle)

        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 9.0 / 16.0),

            title.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: AppleUI.Metric.cardPadTop),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.cardPadH),
            title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.cardPadH),

            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            subtitle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.cardPadH),
            subtitle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.cardPadH),
            subtitle.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -AppleUI.Metric.cardPadBottom),
        ])

        self.onTap(onTap)
        isAccessibilityElement = true
        accessibilityLabel = MobileHomeHeroCard.accessibilityLabel(entry)
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 分区页骨架：3 张大卡骨架（16:9 圆角 12 封面块 + 14 高标题条 + 140×11 副行条）。

final class HomeLargeCardSkeletonView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let outer = UIStackView()
        outer.axis = .vertical
        outer.spacing = AppleUI.Metric.cardSpacing
        outer.alignment = .fill
        outer.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<3 {
            let block = SkeletonBlockView(cornerRadius: AppleUI.Radius.card)
            let bar1 = SkeletonBarView(height: 14)
            let bar2 = SkeletonBarView(width: 140, height: 11)
            let stack = UIStackView(arrangedSubviews: [block, bar1, bar2])
            stack.axis = .vertical
            stack.alignment = .fill
            stack.spacing = 8
            NSLayoutConstraint.activate([
                block.heightAnchor.constraint(equalTo: block.widthAnchor, multiplier: 9.0 / 16.0),
            ])
            outer.addArrangedSubview(stack)
            outer.setCustomSpacing(AppleUI.Metric.cardSpacing, after: stack)
        }
        addSubview(outer)
        self.addFilling(outer)
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
