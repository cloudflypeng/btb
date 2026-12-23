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
final class HomeRankBadgeView: UIView {
    init(rank: Int, size: CGFloat = 24) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        layer.cornerRadius = 6
        layer.cornerCurve = .continuous
        switch rank {
        case 1: backgroundColor = UIColor(hex: 0xFB7299)
        case 2: backgroundColor = UIColor(hex: 0xFB8F3C)
        default: backgroundColor = UIColor(hex: 0x3B9CFF)
        }
        let label = UILabel(
            text: "\(rank)",
            font: UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold),
            color: .white,
            alignment: .center
        )
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "第 \(rank) 名"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 分区标题行

/// 分区标题行：标题 20 bold + 紧跟的 chevron 12 bold label3，高 44，整行可点。
final class HomeSectionHeaderView: HomeActionControl {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        let label = UILabel(
            text: title,
            font: AppleUI.font(AppleUI.Typeface.sectionTitle),
            color: AppleUI.label
        )
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.isUserInteractionEnabled = false

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold)
        ))
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = AppleUI.label3
        chevron.contentMode = .center
        chevron.isUserInteractionEnabled = false

        addSubview(label)
        addSubview(chevron)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: AppleUI.Metric.sectionTitleH),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 10),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])
        self.onTap(onTap)
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - Hero 卡

/// Hero 卡（今日热门第 1 名）：16:9 封面 + 下方文字带（最小高 78），圆角 12 + hero 阴影。
final class HomeHeroCardView: HomeActionControl {
    init(entry: MobileHomeEntry, onTap: @escaping () -> Void) {
        super.init(frame: .zero)

        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 4)
        clipsToBounds = false

        // 裁剪圆角的内部容器（外层保留阴影）。
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        content.isUserInteractionEnabled = false
        content.backgroundColor = AppleUI.card
        content.layer.cornerRadius = AppleUI.Radius.card
        content.layer.cornerCurve = .continuous
        content.clipsToBounds = true
        addSubview(content)
        self.addFilling(content)

        // 封面
        let cover = UIView()
        cover.translatesAutoresizingMaskIntoConstraints = false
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
        content.addSubview(cover)

        // 文字带
        let info = UIView()
        info.translatesAutoresizingMaskIntoConstraints = false
        info.isUserInteractionEnabled = false
        info.backgroundColor = AppleUI.card
        content.addSubview(info)

        let separator = UIView()
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.backgroundColor = AppleUI.sep
        separator.isUserInteractionEnabled = false
        info.addSubview(separator)

        let title = UILabel(
            text: entry.video.title,
            font: AppleUI.font(AppleUI.Typeface.heroTitle),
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
        subtitle.isUserInteractionEnabled = false

        info.addSubview(title)
        info.addSubview(subtitle)

        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: content.topAnchor),
            cover.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 9.0 / 16.0),

            info.topAnchor.constraint(equalTo: cover.bottomAnchor),
            info.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            info.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            info.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            info.heightAnchor.constraint(greaterThanOrEqualToConstant: 78),

            separator.topAnchor.constraint(equalTo: info.topAnchor),
            separator.leadingAnchor.constraint(equalTo: info.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: info.trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: 0.5),

            title.topAnchor.constraint(equalTo: info.topAnchor, constant: 8),
            title.leadingAnchor.constraint(equalTo: info.leadingAnchor, constant: AppleUI.Metric.cardPadH),
            title.trailingAnchor.constraint(equalTo: info.trailingAnchor, constant: -AppleUI.Metric.cardPadH),

            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            subtitle.leadingAnchor.constraint(equalTo: info.leadingAnchor, constant: AppleUI.Metric.cardPadH),
            subtitle.trailingAnchor.constraint(equalTo: info.trailingAnchor, constant: -AppleUI.Metric.cardPadH),
            subtitle.bottomAnchor.constraint(equalTo: info.bottomAnchor, constant: -AppleUI.Metric.cardPadBottom),
        ])

        self.onTap(onTap)
        isAccessibilityElement = true
        accessibilityLabel = MobileHomeHeroCard.accessibilityLabel(entry)
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: AppleUI.Radius.card).cgPath
    }
}

// MARK: - 横滑卡列

/// 横向卡列：内容间距 12，右侧出血到屏边（contentInset 右 20）。
final class HomeRailScrollView: UIScrollView {
    init(items: [UIView], spacing: CGFloat = AppleUI.Metric.railGap) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        alwaysBounceVertical = false
        alwaysBounceHorizontal = false
        contentInsetAdjustmentBehavior = .never
        contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: AppleUI.Metric.pageMargin)

        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            heightAnchor.constraint(equalTo: stack.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 横滑卡：封面 215×121 圆角 8 + 时长角标 + 可选序号徽章 → 标题 17 medium 两行
/// → 副行 13 label2 等宽，文字左右内缩 16、底部 12。
final class HomeRailCardView: HomeActionControl {
    init(entry: MobileHomeEntry, onTap: @escaping () -> Void) {
        super.init(frame: .zero)

        let cover = UIView()
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.isUserInteractionEnabled = false
        cover.layer.cornerRadius = AppleUI.Radius.thumb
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
            let badge = HomeRankBadgeView(rank: rank)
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
        subtitle.isUserInteractionEnabled = false

        addSubview(title)
        addSubview(subtitle)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: AppleUI.Metric.railCardW),

            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.heightAnchor.constraint(equalToConstant: 121),

            title.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 8),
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

/// 未登录的「关注更新」引导卡：215×121、圆角 8、cardInset 底。
final class HomeLoginPromptCardView: UIView {
    init(onLogin: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.cardInset
        layer.cornerRadius = AppleUI.Radius.thumb
        layer.cornerCurve = .continuous

        let label = UILabel(
            text: "登录后查看关注 UP 的更新",
            font: AppleUI.font(AppleUI.Typeface.body),
            color: AppleUI.label2,
            lines: 2,
            alignment: .center
        )

        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle("登录", for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = AppleUI.font(AppleUI.Typeface.body)
        button.backgroundColor = AppleUI.accent
        button.layer.cornerRadius = 16
        button.layer.cornerCurve = .continuous
        button.clipsToBounds = true
        button.addAction(UIAction { _ in onLogin() }, for: .touchUpInside)
        button.accessibilityLabel = "登录"
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 32),
        ])

        let stack = UIStackView(arrangedSubviews: [label, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: AppleUI.Metric.railCardW),
            heightAnchor.constraint(equalToConstant: 121),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 空内容：「暂无内容」caption label3，垂直内距 12。
final class HomeEmptyRowView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let label = UILabel(
            text: "暂无内容",
            font: AppleUI.font(AppleUI.Typeface.caption),
            color: AppleUI.label3
        )
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 横滑卡骨架：3 张（封面块 215×121 圆角 8 + 两条骨架条 180×13 / 110×11）。
final class HomeRailSkeletonView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        var items: [UIView] = []
        for _ in 0..<3 {
            let block = SkeletonBlockView(cornerRadius: AppleUI.Radius.thumb)
            let bar1 = SkeletonBarView(width: 180, height: 13)
            let bar2 = SkeletonBarView(width: 110, height: 11)
            let stack = UIStackView(arrangedSubviews: [block, bar1, bar2])
            stack.axis = .vertical
            stack.alignment = .leading
            stack.spacing = 8
            NSLayoutConstraint.activate([
                block.widthAnchor.constraint(equalToConstant: AppleUI.Metric.railCardW),
                block.heightAnchor.constraint(equalToConstant: 121),
            ])
            items.append(stack)
        }
        let rail = HomeRailScrollView(items: items)
        rail.isAccessibilityElement = false
        rail.accessibilityElementsHidden = true
        addSubview(rail)
        NSLayoutConstraint.activate([
            rail.topAnchor.constraint(equalTo: topAnchor),
            rail.leadingAnchor.constraint(equalTo: leadingAnchor),
            rail.trailingAnchor.constraint(equalTo: trailingAnchor),
            rail.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 分区页大卡

/// 单列大卡：16:9 封面（圆角 12、时长角标右下、可选序号徽章左上）
/// → 标题 17 medium 两行 → 副行 13 label2 等宽，文字左右 16，底部 12。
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
            let badge = HomeRankBadgeView(rank: rank)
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
        subtitle.isUserInteractionEnabled = false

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
