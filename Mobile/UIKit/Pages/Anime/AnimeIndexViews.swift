import UIKit

// MARK: - 空提示（timeline / rank / day 共用）

/// 番剧空态：图标 32 light tertiary + 标题 14 semibold + 说明 12 secondary，顶部留 80。
final class AnimeEmptyHintView: UIView {
    init(icon: String, title: String, message: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = UIImageView(image: AnimeStyle.symbol(icon, size: 32, weight: .light))
        iconView.tintColor = AppThemeUI.tertiary
        iconView.contentMode = .scaleAspectFit
        let titleLabel = AnimeStyle.label(title, 14, .semibold, color: AppThemeUI.text, alignment: .center)
        let messageLabel = AnimeStyle.label(message, 12, color: AppThemeUI.secondary, alignment: .center)

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, messageLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 80),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 时间表日期选择

/// 日期胶囊：58×46、圆角 10；上行「今天」/「周X」10.5 semibold，下行 MM-dd 11.5 bold 等宽。
final class AnimeDayChipView: ActionControl {
    init(day: AnimeTimelineDay, selected: Bool, onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: true, onTap: onTap)
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        backgroundColor = selected ? AppThemeUI.selected : AppThemeUI.chip

        let textColor = selected ? AppThemeUI.selectedText : AppThemeUI.secondary
        let topLabel = AnimeStyle.label(
            day.isTodayDay ? "今天" : day.weekdayTitle,
            10.5,
            .semibold,
            color: textColor,
            alignment: .center
        )
        let bottomLabel = AnimeStyle.label(
            Self.shortDate(day.date),
            11.5,
            .bold,
            color: textColor,
            alignment: .center,
            numeric: true
        )
        let stack = UIStackView(arrangedSubviews: [topLabel, bottomLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isUserInteractionEnabled = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 58),
            heightAnchor.constraint(equalToConstant: 46),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "\(day.isTodayDay ? "今天" : day.weekdayTitle) \(Self.shortDate(day.date))"
        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func shortDate(_ date: String) -> String {
        let parts = date.split(separator: "-")
        guard parts.count == 3 else { return date }
        return "\(parts[1])-\(parts[2])"
    }
}

// MARK: - 时间表卡片

/// 时间表卡片（`MobileAnimeTimelineCard`）：104×66 封面（未开播加暗层与胶囊）+ 标题两行 +
/// 更新至胶囊 + 更新时间；卡片 surface 圆角 12、0.5 divider 描边。
final class AnimeTimelineCardView: ActionControl {
    init(episode: AnimeTimelineEpisode, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: true, onTap: onTap)
        isAccessibilityElement = true
        accessibilityLabel = episode.title
        accessibilityTraits = .button

        let card = AnimeCardView(interactive: false)
        addFilling(card)

        let coverBox = UIView()
        coverBox.translatesAutoresizingMaskIntoConstraints = false
        coverBox.isUserInteractionEnabled = false
        coverBox.clipsToBounds = true
        coverBox.layer.cornerRadius = 8
        coverBox.layer.cornerCurve = .continuous

        let cover = RemoteImageView()
        cover.setImage(url: episode.coverURL)
        cover.layer.cornerRadius = 8
        cover.layer.cornerCurve = .continuous
        coverBox.addFilling(cover)

        if !episode.isPublished {
            let dim = UIView()
            dim.translatesAutoresizingMaskIntoConstraints = false
            dim.backgroundColor = UIColor.black.withAlphaComponent(0.45)
            dim.layer.cornerRadius = 8
            dim.layer.cornerCurve = .continuous
            coverBox.addFilling(dim)

            let badgeLabel = AnimeStyle.label("未开播", 10, .semibold, color: .white)
            let badge = UIView()
            badge.translatesAutoresizingMaskIntoConstraints = false
            badge.backgroundColor = UIColor.black.withAlphaComponent(0.55)
            badge.layer.cornerRadius = 9.5
            badge.addSubview(badgeLabel)
            coverBox.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.centerXAnchor.constraint(equalTo: coverBox.centerXAnchor),
                badge.centerYAnchor.constraint(equalTo: coverBox.centerYAnchor),
                badge.heightAnchor.constraint(equalToConstant: 19),
                badgeLabel.leadingAnchor.constraint(equalTo: badge.leadingAnchor, constant: 6),
                badgeLabel.trailingAnchor.constraint(equalTo: badge.trailingAnchor, constant: -6),
                badgeLabel.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            ])
        }

        let titleLabel = AnimeStyle.label(
            episode.title,
            13,
            .semibold,
            color: AppThemeUI.text,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail

        let metaRow = UIStackView()
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 6
        metaRow.isUserInteractionEnabled = false

        if let index = episode.pubIndex, !index.isEmpty {
            let pillLabel = AnimeStyle.label(index, 10, .semibold, color: AppThemeUI.brand)
            let pill = UIView()
            pill.translatesAutoresizingMaskIntoConstraints = false
            pill.backgroundColor = AppThemeUI.brand.withAlphaComponent(0.12)
            pill.layer.cornerRadius = 8.5
            pill.isUserInteractionEnabled = false
            pill.addSubview(pillLabel)
            NSLayoutConstraint.activate([
                pill.heightAnchor.constraint(equalToConstant: 17),
                pillLabel.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 6),
                pillLabel.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -6),
                pillLabel.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            ])
            metaRow.addArrangedSubview(pill)
        }
        if let time = episode.pubTime, !time.isEmpty {
            let timeLabel = AnimeStyle.label(time, 10.5, color: AppThemeUI.secondary, numeric: true)
            metaRow.addArrangedSubview(timeLabel)
        }

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 5
        textStack.isUserInteractionEnabled = false
        textStack.addArrangedSubview(titleLabel)
        if metaRow.arrangedSubviews.count > 0 {
            textStack.addArrangedSubview(metaRow)
        }

        let row = UIStackView(arrangedSubviews: [coverBox, textStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 11
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isUserInteractionEnabled = false
        addSubview(row)

        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        NSLayoutConstraint.activate([
            coverBox.widthAnchor.constraint(equalToConstant: 104),
            coverBox.heightAnchor.constraint(equalToConstant: 66),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9),
            textStack.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 排行榜行

/// 排行行（`MobileAnimeRankRow`）：名次 16 heavy 等宽（1 橙 / 2 银 / 3 铜 / 其它 tertiary）
/// + 48×66 封面 + 标题/评分/播放/更新行 + chevron。
final class AnimeRankRowView: ActionControl {
    init(item: AnimeRankItem, onTap: @escaping () -> Void) {
        super.init(pressScale: nil, haptic: true, onTap: onTap)
        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityTraits = .button

        let rankLabel = AnimeStyle.label(
            item.rank.map(String.init) ?? "–",
            16,
            .heavy,
            color: Self.rankColor(item.rank),
            alignment: .center,
            numeric: true
        )
        rankLabel.setContentHuggingPriority(.required, for: .horizontal)
        rankLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let cover = RemoteImageView()
        cover.setImage(url: item.coverURL)
        cover.layer.cornerRadius = 7
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        NSLayoutConstraint.activate([
            cover.widthAnchor.constraint(equalToConstant: 48),
            cover.heightAnchor.constraint(equalToConstant: 66),
        ])

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 4
        textStack.isUserInteractionEnabled = false

        let titleLabel = AnimeStyle.label(item.title, 13.5, .semibold, color: AppThemeUI.text)
        titleLabel.lineBreakMode = .byTruncatingTail
        textStack.addArrangedSubview(titleLabel)

        let metaRow = UIStackView()
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 7
        if let rating = item.rating, !rating.isEmpty {
            metaRow.addArrangedSubview(AnimeStyle.label(rating, 10.5, .bold, color: .orange))
        }
        if let plays = item.iconText, !plays.isEmpty, plays != "-" {
            metaRow.addArrangedSubview(AnimeStyle.label("\(plays)播放", 10.5, color: AppThemeUI.secondary))
        }
        if metaRow.arrangedSubviews.count > 0 {
            textStack.addArrangedSubview(metaRow)
        }

        if let line = item.newEp?.indexShow ?? item.newEp?.desc, !line.isEmpty {
            let epLabel = AnimeStyle.label(line, 10.5, color: AppThemeUI.secondary)
            epLabel.lineBreakMode = .byTruncatingTail
            textStack.addArrangedSubview(epLabel)
        }

        let chevron = UIImageView(image: AnimeStyle.symbol("chevron.right", size: 11, weight: .semibold))
        chevron.tintColor = AppThemeUI.tertiary
        chevron.contentMode = .scaleAspectFit
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [rankLabel, cover, textStack, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 11
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isUserInteractionEnabled = false
        addSubview(row)

        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        rankLabel.widthAnchor.constraint(equalToConstant: 26).isActive = true

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func rankColor(_ rank: Int?) -> UIColor {
        switch rank ?? 0 {
        case 1: return UIColor(hex: 0xF28C26)
        case 2: return UIColor(hex: 0x9EA8B8)
        case 3: return UIColor(hex: 0xC77A47)
        default: return AppThemeUI.tertiary
        }
    }
}
