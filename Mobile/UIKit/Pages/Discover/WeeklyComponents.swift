import UIKit

// MARK: - 每周必看条目卡（MobileWeeklyView.card 的 UIKit 版）

/// 每周必看条目卡：可选的 1–3 名序号徽章（20×20、圆角 6）→ 封面 120×68（圆角 6）
/// → 标题 bodyMedium 两行 + 副标题 meta 一行；卡片圆角 8、内距 12、0.5pt 描边。
final class WeeklyEntryCardView: UIView {
    init(index: Int, entry: PlaceholderData.WeeklyEntry) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.canvas
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        layer.borderColor = BiliUI.line.resolvedColor(with: traitCollection).cgColor

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false

        if index < 3 {
            row.addArrangedSubview(WeeklyRankBadgeView(rank: index + 1))
        }

        let coverHost = UIView()
        coverHost.translatesAutoresizingMaskIntoConstraints = false
        coverHost.backgroundColor = BiliUI.canvasAlt
        coverHost.layer.cornerRadius = 6
        coverHost.layer.cornerCurve = .continuous
        coverHost.clipsToBounds = true
        let cover = RemoteImageView()
        cover.placeholderIcon = nil
        cover.setImage(url: entry.coverURL)
        coverHost.addFilling(cover)
        NSLayoutConstraint.activate([
            coverHost.widthAnchor.constraint(equalToConstant: 120),
            coverHost.heightAnchor.constraint(equalToConstant: 68),
        ])
        row.addArrangedSubview(coverHost)

        let titleLabel = UILabel.bili(entry.title, .bodyMedium, color: BiliUI.ink, lines: 2)
        titleLabel.lineBreakMode = .byTruncatingTail
        let introLabel = UILabel.bili(entry.intro, .meta, color: BiliUI.ink3)
        introLabel.lineBreakMode = .byTruncatingTail
        let info = UIStackView(arrangedSubviews: [titleLabel, introLabel])
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 6
        row.addArrangedSubview(info)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        layer.borderColor = BiliUI.line.resolvedColor(with: traitCollection).cgColor
    }
}

/// 每周必看前 3 名序号徽章：1 粉 / 2 橙 #FF7F24 / 3 蓝 #3EA6FF，白字 13 semibold。
private final class WeeklyRankBadgeView: UIView {
    init(rank: Int) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = 6
        layer.cornerCurve = .continuous
        switch rank {
        case 1: backgroundColor = BiliUI.pink
        case 2: backgroundColor = UIColor(hex: 0xFF7F24)
        default: backgroundColor = UIColor(hex: 0x3EA6FF)
        }
        let label = UILabel(
            text: "\(rank)",
            font: AppleUI.font(size: 13, weight: .semibold),
            color: .white,
            alignment: .center
        )
        addSubviewsAndPin(label)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 20),
            heightAnchor.constraint(equalToConstant: 20),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "第 \(rank) 名"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 底部进度（「本期已看完 x/y」+ 4pt 进度条）

/// 每周必看底部进度：文案 caption 居中 + 轨道 4pt 胶囊 + 粉色进度。
final class WeeklyProgressView: UIView {
    private let fill = UIView()
    private let fraction: CGFloat

    init(watched: Int, total: Int) {
        self.fraction = total > 0 ? min(1, max(0, CGFloat(watched) / CGFloat(total))) : 0
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel.bili(
            "本期已看完 \(watched)/\(total)",
            .caption,
            color: BiliUI.ink3,
            alignment: .center
        )

        let track = UIView()
        track.translatesAutoresizingMaskIntoConstraints = false
        track.backgroundColor = BiliUI.canvasAlt
        track.layer.cornerRadius = 2
        track.layer.cornerCurve = .continuous
        track.clipsToBounds = true

        fill.translatesAutoresizingMaskIntoConstraints = false
        fill.backgroundColor = BiliUI.pink
        fill.layer.cornerRadius = 2
        fill.layer.cornerCurve = .continuous
        track.addSubview(fill)

        let stack = UIStackView(arrangedSubviews: [label, track])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            track.heightAnchor.constraint(equalToConstant: 4),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let track = fill.superview else { return }
        fill.frame = CGRect(x: 0, y: 0, width: track.bounds.width * fraction, height: track.bounds.height)
    }
}

// MARK: - 骨架（每周必看 / 通用条目卡骨架）

/// 每周必看条目卡骨架：封面块 120×68 + 两条骨架条（15 高 / 100×12）。
final class WeeklySkeletonCardView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = BiliUI.canvas
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        layer.borderColor = BiliUI.line.resolvedColor(with: traitCollection).cgColor

        let block = SkeletonBlockView(cornerRadius: 6)
        NSLayoutConstraint.activate([
            block.widthAnchor.constraint(equalToConstant: 120),
            block.heightAnchor.constraint(equalToConstant: 68),
        ])
        let bar1 = SkeletonBarView(height: 15)
        let bar2 = SkeletonBarView(width: 100, height: 12)
        let info = UIStackView(arrangedSubviews: [bar1, bar2])
        info.axis = .vertical
        info.alignment = .fill
        info.spacing = 8

        let row = UIStackView(arrangedSubviews: [block, info])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        layer.borderColor = BiliUI.line.resolvedColor(with: traitCollection).cgColor
    }
}

// MARK: - 小工具

extension UIView {
    /// 加一个子视图并钉满（仅限内部小工具调用）。
    fileprivate func addSubviewsAndPin(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: topAnchor),
            child.bottomAnchor.constraint(equalTo: bottomAnchor),
            child.leadingAnchor.constraint(equalTo: leadingAnchor),
            child.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }
}
