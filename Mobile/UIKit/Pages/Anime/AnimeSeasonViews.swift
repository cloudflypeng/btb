import UIKit

// MARK: - 详情头图

/// 番剧详情头图（`hero`）：190 高背景图 + 上浅下深蒙层 + 88×120 封面（阴影/白描边）+
/// 标题两行 / 评分 / 地区 / 更新信息 / 追番数。
final class AnimeSeasonHeroView: UIView {
    private let gradient = CAGradientLayer()

    init(season: AnimeSeason) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        backgroundColor = .black

        let background = RemoteImageView()
        background.setImage(url: season.backgroundURL)
        addFilling(background)

        gradient.colors = [
            UIColor.black.withAlphaComponent(0.08).cgColor,
            UIColor.black.withAlphaComponent(0.82).cgColor,
        ]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        layer.addSublayer(gradient)

        let coverBox = UIView()
        coverBox.translatesAutoresizingMaskIntoConstraints = false
        coverBox.isUserInteractionEnabled = false
        coverBox.layer.shadowColor = UIColor.black.cgColor
        coverBox.layer.shadowOpacity = 0.4
        coverBox.layer.shadowRadius = 10
        coverBox.layer.shadowOffset = CGSize(width: 0, height: 5)

        let cover = RemoteImageView()
        cover.setImage(url: season.coverURL)
        cover.layer.cornerRadius = 9
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        coverBox.addFilling(cover)

        let border = UIView()
        border.translatesAutoresizingMaskIntoConstraints = false
        border.isUserInteractionEnabled = false
        border.layer.cornerRadius = 9
        border.layer.cornerCurve = .continuous
        border.layer.borderWidth = 0.5
        border.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
        coverBox.addFilling(border)

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 5
        textStack.isUserInteractionEnabled = false

        let titleLabel = UILabel(text: season.title, font: AnimeStyle.font(18, .bold), color: .white, lines: 2)
        titleLabel.lineBreakMode = .byTruncatingTail
        textStack.addArrangedSubview(titleLabel)

        let ratingRow = UIStackView()
        ratingRow.axis = .horizontal
        ratingRow.alignment = .center
        ratingRow.spacing = 9
        if let rating = season.rating, (rating.score ?? 0) > 0 {
            let star = UIImageView(image: AnimeStyle.symbol("star.fill", size: 9, weight: .regular))
            star.tintColor = .orange
            star.contentMode = .scaleAspectFit
            star.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                star.widthAnchor.constraint(equalToConstant: 11),
                star.heightAnchor.constraint(equalToConstant: 11),
            ])
            let value = AnimeStyle.label(rating.text, 11.5, .bold, color: .orange)
            let pair = UIStackView(arrangedSubviews: [star, value])
            pair.axis = .horizontal
            pair.alignment = .center
            pair.spacing = 3
            ratingRow.addArrangedSubview(pair)
        }
        if !season.areaText.isEmpty {
            ratingRow.addArrangedSubview(
                AnimeStyle.label(season.areaText, 11, color: UIColor.white.withAlphaComponent(0.78))
            )
        }
        if ratingRow.arrangedSubviews.count > 0 {
            let spacer = UIView()
            spacer.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
            ratingRow.addArrangedSubview(spacer)
            textStack.addArrangedSubview(ratingRow)
        }

        if let desc = season.newEp?.desc, !desc.isEmpty {
            let descLabel = AnimeStyle.label(desc, 11, color: UIColor.white.withAlphaComponent(0.78))
            descLabel.lineBreakMode = .byTruncatingTail
            textStack.addArrangedSubview(descLabel)
        }
        if let followText = season.stat?.followText, !followText.isEmpty {
            let followLabel = AnimeStyle.label(followText, 10.5, color: UIColor.white.withAlphaComponent(0.62))
            followLabel.lineBreakMode = .byTruncatingTail
            textStack.addArrangedSubview(followLabel)
        }

        let row = UIStackView(arrangedSubviews: [coverBox, textStack])
        row.axis = .horizontal
        row.alignment = .bottom
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isUserInteractionEnabled = false
        addSubview(row)

        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 190),
            coverBox.widthAnchor.constraint(equalToConstant: 88),
            coverBox.heightAnchor.constraint(equalToConstant: 120),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -13),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        CATransaction.commit()
    }
}

// MARK: - 选集网格

/// 选集格（LazyVGrid adaptive(minimum: 70), spacing 7)：按实际宽度算列数，每格高 38。
final class AnimeEpisodeGridView: UIView {
    private let buttons: [AnimeEpisodeButton]
    private let minItemWidth: CGFloat = 70
    private let spacing: CGFloat = 7
    private let itemHeight: CGFloat = 38
    private var lastLayoutWidth: CGFloat = 0

    init(episodes: [AnimeEpisode], selectedEPID: Int64?, onSelect: @escaping (AnimeEpisode) -> Void) {
        self.buttons = episodes.map { episode in
            AnimeEpisodeButton(episode: episode, selected: episode.epID == selectedEPID) {
                onSelect(episode)
            }
        }
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .vertical)
        for button in buttons {
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func columnCount(for width: CGFloat) -> Int {
        guard width > 0 else { return 1 }
        return max(1, Int((width + spacing) / (minItemWidth + spacing)))
    }

    private func totalHeight(for width: CGFloat) -> CGFloat {
        guard !buttons.isEmpty else { return 0 }
        let columns = columnCount(for: width > 0 ? width : 320)
        let rows = Int(ceil(Double(buttons.count) / Double(columns)))
        return CGFloat(rows) * itemHeight + CGFloat(max(0, rows - 1)) * spacing
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: totalHeight(for: bounds.width))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 0 else { return }
        if abs(width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = width
            invalidateIntrinsicContentSize()
        }
        let columns = columnCount(for: width)
        let itemWidth = (width - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        for (index, button) in buttons.enumerated() {
            let row = index / columns
            let column = index % columns
            button.frame = CGRect(
                x: CGFloat(column) * (itemWidth + spacing),
                y: CGFloat(row) * (itemHeight + spacing),
                width: itemWidth,
                height: itemHeight
            )
        }
    }
}

/// 选集格按钮：11.5 semibold 标题 + 可选 8.5 medium 角标；高 38、圆角 8；
/// 选中反色（selected / selectedText），未选 chip / text。
final class AnimeEpisodeButton: ActionControl {
    init(episode: AnimeEpisode, selected: Bool, onTap: @escaping () -> Void) {
        super.init(pressScale: 0.96, haptic: true, onTap: onTap)
        translatesAutoresizingMaskIntoConstraints = true
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        backgroundColor = selected ? AppThemeUI.selected : AppThemeUI.chip

        let textColor = selected ? AppThemeUI.selectedText : AppThemeUI.text
        let titleLabel = AnimeStyle.label(
            episode.title.isEmpty ? "正片" : episode.title,
            11.5,
            .semibold,
            color: textColor,
            alignment: .center
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isUserInteractionEnabled = false

        if let badge = episode.badge, !badge.isEmpty {
            let badgeLabel = AnimeStyle.label(badge, 8.5, .medium, color: textColor, alignment: .center)
            badgeLabel.lineBreakMode = .byTruncatingTail
            stack.addArrangedSubview(badgeLabel)
        }
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 3),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -3),
        ])
        isAccessibilityElement = true
        accessibilityLabel = episode.title.isEmpty ? "正片" : episode.title
        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 短评行

/// 短评行（`MobileAnimeReviewRow`）：28 头像 + 昵称 / 分数 / 时间 + 正文 6 行 + 进度 / 点赞。
final class AnimeReviewRowView: UIView {
    init(review: AnimeReview) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let avatar = AvatarImageView(url: review.author?.avatarURL, size: 28)

        let header = UIStackView()
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 7

        let nameLabel = AnimeStyle.label(review.authorName, 11.5, .semibold, color: AppThemeUI.text)
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)
        header.addArrangedSubview(nameLabel)

        if let score = review.score, score > 0 {
            let scoreLabel = AnimeStyle.label("\(score) 分", 9.5, .bold, color: .orange)
            scoreLabel.setContentHuggingPriority(.required, for: .horizontal)
            header.addArrangedSubview(scoreLabel)
        }
        if let time = review.pushTimeStr, !time.isEmpty {
            let timeLabel = AnimeStyle.label(time, 10, color: AppThemeUI.tertiary)
            timeLabel.setContentHuggingPriority(.required, for: .horizontal)
            header.addArrangedSubview(timeLabel)
        }
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        header.addArrangedSubview(spacer)

        let contentLabel = AnimeStyle.label(review.content, 12, color: AppThemeUI.secondary, lines: 6)
        contentLabel.lineBreakMode = .byTruncatingTail

        let footer = UIStackView()
        footer.axis = .horizontal
        footer.alignment = .center
        footer.spacing = 9
        if let progress = review.progress, !progress.isEmpty {
            footer.addArrangedSubview(AnimeStyle.label(progress, 10, color: AppThemeUI.tertiary))
        }
        if let likes = review.stat?.likes, likes > 0 {
            let icon = UIImageView(image: AnimeStyle.symbol("hand.thumbsup", size: 10, weight: .regular))
            icon.tintColor = AppThemeUI.tertiary
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 12),
                icon.heightAnchor.constraint(equalToConstant: 12),
            ])
            let likeLabel = AnimeStyle.label("\(likes)", 10, color: AppThemeUI.tertiary)
            let pair = UIStackView(arrangedSubviews: [icon, likeLabel])
            pair.axis = .horizontal
            pair.alignment = .center
            pair.spacing = 3
            footer.addArrangedSubview(pair)
        }

        let textStack = UIStackView(arrangedSubviews: [header, contentLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 4
        if footer.arrangedSubviews.count > 0 {
            textStack.addArrangedSubview(footer)
        }

        let row = UIStackView(arrangedSubviews: [avatar, textStack])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 9
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
