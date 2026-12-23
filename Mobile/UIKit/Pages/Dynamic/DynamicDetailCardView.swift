import UIKit

/// 动态详情卡（`MobileDynamicCardView` 的 UIKit 版，isDetail = true）。
///
/// 圆角 14 `surface` 底、内边距 14、纵向间距 10：头像 42 头行 → 正文 14.5 →
/// 视频卡 / 图片网格 / 番剧·直播·专栏卡 → 转发引用 → 行动行（转发 / 评论 / 赞）。
final class DynamicDetailCardView: UIView {
    private let card: DynamicCard
    private let onOpen: (() -> Void)?
    private let onComment: (() -> Void)?
    private let onOpenUP: ((DynamicAuthor) -> Void)?
    private let onOpenPGC: ((Int64) -> Void)?
    private let onOpenLive: ((DynamicLiveAttachment) -> Void)?
    private let onOpenImage: (([DynamicPicture], Int) -> Void)?
    private let onOpenVideo: ((DynamicVideoAttachment, DynamicAuthor) -> Void)?
    private let onShare: ((URL) -> Void)?

    init(
        card: DynamicCard,
        onOpen: (() -> Void)? = nil,
        onComment: (() -> Void)? = nil,
        onOpenUP: ((DynamicAuthor) -> Void)? = nil,
        onOpenPGC: ((Int64) -> Void)? = nil,
        onOpenLive: ((DynamicLiveAttachment) -> Void)? = nil,
        onOpenImage: (([DynamicPicture], Int) -> Void)? = nil,
        onOpenVideo: ((DynamicVideoAttachment, DynamicAuthor) -> Void)? = nil,
        onShare: ((URL) -> Void)? = nil
    ) {
        self.card = card
        self.onOpen = onOpen
        self.onComment = onComment
        self.onOpenUP = onOpenUP
        self.onOpenPGC = onOpenPGC
        self.onOpenLive = onOpenLive
        self.onOpenImage = onOpenImage
        self.onOpenVideo = onOpenVideo
        self.onShare = onShare
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppThemeUI.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        build()
        if onOpen != nil {
            isUserInteractionEnabled = true
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleCardTap))
            addGestureRecognizer(tap)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handleCardTap() {
        onOpen?()
    }

    private var webURL: URL {
        URL(string: "https://t.bilibili.com/\(card.id)") ?? URL(string: "https://t.bilibili.com")!
    }

    private func authorTap() -> (() -> Void)? {
        if let pgc = card.attachment.pgc,
           let seasonID = Int64(pgc.seasonID),
           let onOpenPGC {
            return { onOpenPGC(seasonID) }
        }
        guard let onOpenUP, card.author.mid != nil else { return nil }
        return { [card] in onOpenUP(card.author) }
    }

    // MARK: 组装

    private func build() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        addFilling(stack, insets: UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))

        stack.addArrangedSubview(makeHeader())
        if !card.text.isEmpty {
            stack.addArrangedSubview(makeTextLabel(card.text))
        }
        if let attachmentView = makeAttachment() {
            stack.addArrangedSubview(attachmentView)
        }
        if let orig = card.orig {
            stack.addArrangedSubview(makeQuote(orig))
        }
        stack.addArrangedSubview(makeActionBar())
    }

    // MARK: 头部

    private func makeHeader() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false

        let tap = authorTap()
        let avatar = AvatarImageView(url: card.author.avatarURL, size: 42)
        let avatarView: UIView
        if let tap {
            let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: tap)
            control.addFilling(avatar)
            control.isAccessibilityElement = true
            control.accessibilityLabel = card.author.name
            control.accessibilityTraits = .button
            avatarView = control
        } else {
            avatarView = avatar
        }
        avatarView.setContentHuggingPriority(.required, for: .horizontal)
        avatarView.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.addArrangedSubview(avatarView)

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 3
        info.translatesAutoresizingMaskIntoConstraints = false

        let nameRow = UIStackView()
        nameRow.axis = .horizontal
        nameRow.alignment = .center
        nameRow.spacing = 6
        nameRow.translatesAutoresizingMaskIntoConstraints = false

        let nameLabel = UILabel(text: card.author.name, font: .systemFont(ofSize: 13, weight: .semibold), color: AppThemeUI.text)
        nameLabel.lineBreakMode = .byTruncatingTail
        if let tap {
            let nameControl = DynamicHitControl(pressScale: nil, haptic: false, onTap: tap)
            nameControl.addFilling(nameLabel)
            nameControl.isAccessibilityElement = true
            nameControl.accessibilityLabel = card.author.name
            nameControl.accessibilityTraits = .button
            nameRow.addArrangedSubview(nameControl)
        } else {
            nameRow.addArrangedSubview(nameLabel)
        }
        if card.author.isTop {
            let top = DynamicBadgeView(
                text: "置顶",
                font: .systemFont(ofSize: 9.5, weight: .semibold),
                textColor: AppThemeUI.brand,
                background: AppThemeUI.brand.withAlphaComponent(0.12),
                cornerRadius: 8,
                horizontalPadding: 5,
                height: 16
            )
            nameRow.addArrangedSubview(top)
        }
        info.addArrangedSubview(nameRow)

        let actionText = card.author.pubAction.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeText = card.author.pubTime
        if !actionText.isEmpty || !timeText.isEmpty {
            let metaRow = UIStackView()
            metaRow.axis = .horizontal
            metaRow.alignment = .center
            metaRow.spacing = 6
            metaRow.translatesAutoresizingMaskIntoConstraints = false
            if !actionText.isEmpty {
                metaRow.addArrangedSubview(UILabel(text: actionText, font: .systemFont(ofSize: 11), color: AppThemeUI.secondary))
            }
            if !timeText.isEmpty {
                metaRow.addArrangedSubview(UILabel(text: timeText, font: .systemFont(ofSize: 11), color: AppThemeUI.tertiary))
            }
            info.addArrangedSubview(metaRow)
        }
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(info)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        let share = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self else { return }
            self.onShare?(self.webURL)
        })
        let shareIcon = UIImageView(image: UIImage(
            systemName: "square.and.arrow.up",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        ))
        shareIcon.tintColor = AppThemeUI.tertiary
        shareIcon.contentMode = .scaleAspectFit
        shareIcon.translatesAutoresizingMaskIntoConstraints = false
        shareIcon.isUserInteractionEnabled = false
        share.addSubview(shareIcon)
        NSLayoutConstraint.activate([
            share.widthAnchor.constraint(equalToConstant: 28),
            share.heightAnchor.constraint(equalToConstant: 28),
            shareIcon.centerXAnchor.constraint(equalTo: share.centerXAnchor),
            shareIcon.centerYAnchor.constraint(equalTo: share.centerYAnchor),
        ])
        share.isAccessibilityElement = true
        share.accessibilityLabel = "分享"
        share.accessibilityTraits = .button
        row.addArrangedSubview(share)

        return row
    }

    // MARK: 正文

    private func makeTextLabel(_ text: String) -> UILabel {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.textColor = AppThemeUI.text
        label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .font: UIFont.systemFont(ofSize: 14.5),
                .paragraphStyle: paragraph,
            ]
        )
        return label
    }

    // MARK: 附件

    private func makeAttachment() -> UIView? {
        let attachment = card.attachment
        if let video = attachment.video {
            return makeVideoCard(video)
        }
        if !attachment.pictures.isEmpty {
            return DynamicImageGridView(pictures: attachment.pictures, onSelect: onOpenImage)
        }
        if let pgc = attachment.pgc {
            let title = pgc.title.isEmpty ? "番剧" : pgc.title
            let seasonID = Int64(pgc.seasonID)
            let tap: (() -> Void)?
            if let onOpenPGC, let seasonID {
                tap = { onOpenPGC(seasonID) }
            } else {
                tap = nil
            }
            return makeMediaCard(cover: pgc.coverURL, badge: pgc.badge, title: title, subtitle: "番剧", onTap: tap)
        }
        if let live = attachment.live {
            let tap: (() -> Void)?
            if let onOpenLive {
                tap = { onOpenLive(live) }
            } else {
                tap = nil
            }
            return makeMediaCard(cover: live.coverURL, badge: "直播中", title: live.title, subtitle: live.areaName, onTap: tap)
        }
        if let article = attachment.article {
            return makeMediaCard(cover: article.coverURL, badge: "专栏", title: article.title, subtitle: article.summary, onTap: nil)
        }
        return nil
    }

    private func makeVideoCard(_ video: DynamicVideoAttachment) -> UIView {
        let playable = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            guard let self else { return }
            self.onOpenVideo?(video, self.card.author)
        })
        playable.backgroundColor = AppThemeUI.chip
        playable.layer.cornerRadius = 10
        playable.layer.cornerCurve = .continuous

        let coverHost = UIView()
        coverHost.translatesAutoresizingMaskIntoConstraints = false
        coverHost.isUserInteractionEnabled = false
        coverHost.layer.cornerRadius = 8
        coverHost.layer.cornerCurve = .continuous
        coverHost.clipsToBounds = true
        coverHost.backgroundColor = BiliUI.canvasAlt
        let cover = RemoteImageView()
        cover.placeholderIcon = "play.rectangle"
        cover.setImage(url: video.coverURL)
        coverHost.addFilling(cover)
        if !video.durationText.isEmpty {
            let badge = DynamicBadgeView(
                text: video.durationText,
                font: .systemFont(ofSize: 10, weight: .medium),
                textColor: .white,
                background: UIColor.black.withAlphaComponent(0.65),
                cornerRadius: 3,
                horizontalPadding: 4,
                verticalPadding: 1
            )
            coverHost.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: coverHost.trailingAnchor, constant: -5),
                badge.bottomAnchor.constraint(equalTo: coverHost.bottomAnchor, constant: -5),
            ])
        }

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 5
        info.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel(
            text: video.title.isEmpty ? "视频" : video.title,
            font: .systemFont(ofSize: 13, weight: .semibold),
            color: AppThemeUI.text,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(title)

        if !video.desc.isEmpty {
            let desc = UILabel(text: video.desc, font: .systemFont(ofSize: 11.5), color: AppThemeUI.secondary, lines: 2)
            desc.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(desc)
        }

        let meta = UIStackView()
        meta.axis = .horizontal
        meta.alignment = .center
        meta.spacing = 8
        meta.translatesAutoresizingMaskIntoConstraints = false
        if !video.playText.isEmpty {
            let play = makeIconText(
                symbol: "play.rectangle",
                text: video.playText,
                font: .systemFont(ofSize: 10.5),
                color: AppThemeUI.tertiary
            )
            meta.addArrangedSubview(play)
        }
        let author = UILabel(text: card.author.name, font: .systemFont(ofSize: 10.5), color: AppThemeUI.tertiary)
        author.lineBreakMode = .byTruncatingTail
        meta.addArrangedSubview(author)
        info.addArrangedSubview(meta)
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [coverHost, info])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        playable.addFilling(row, insets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))

        NSLayoutConstraint.activate([
            coverHost.widthAnchor.constraint(equalToConstant: 150),
            coverHost.heightAnchor.constraint(equalTo: coverHost.widthAnchor, multiplier: 9.0 / 16.0),
        ])
        return playable
    }

    private func makeMediaCard(cover coverURL: URL?, badge: String, title: String, subtitle: String, onTap: (() -> Void)?) -> UIView {
        let container: UIView
        if let onTap {
            let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: onTap)
            container = control
        } else {
            container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
        }
        container.backgroundColor = AppThemeUI.chip
        container.layer.cornerRadius = 10
        container.layer.cornerCurve = .continuous

        let cover = RemoteImageView()
        cover.placeholderIcon = "play.rectangle"
        cover.setImage(url: coverURL)
        cover.layer.cornerRadius = 8
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.backgroundColor = AppThemeUI.chip
        cover.isUserInteractionEnabled = false

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 6
        info.translatesAutoresizingMaskIntoConstraints = false

        if !badge.isEmpty {
            info.addArrangedSubview(UILabel(text: badge, font: .systemFont(ofSize: 10, weight: .semibold), color: AppThemeUI.brand))
        }
        let titleLabel = UILabel(text: title, font: .systemFont(ofSize: 13, weight: .semibold), color: AppThemeUI.text, lines: 3)
        titleLabel.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(titleLabel)
        if !subtitle.isEmpty {
            let subtitleLabel = UILabel(text: subtitle, font: .systemFont(ofSize: 11), color: AppThemeUI.secondary, lines: 2)
            subtitleLabel.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(subtitleLabel)
        }
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [cover, info])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addFilling(row, insets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))

        NSLayoutConstraint.activate([
            cover.widthAnchor.constraint(equalToConstant: 84),
            cover.heightAnchor.constraint(equalToConstant: 112),
        ])
        return container
    }

    // MARK: 转发引用

    private func makeQuote(_ orig: DynamicOriginal) -> UIView {
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = AppThemeUI.chip
        box.layer.cornerRadius = 10
        box.layer.cornerCurve = .continuous

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addFilling(stack, insets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))

        let head = UIStackView()
        head.axis = .horizontal
        head.alignment = .center
        head.spacing = 6
        head.translatesAutoresizingMaskIntoConstraints = false
        let avatar = AvatarImageView(url: orig.author.avatarURL, size: 20)
        head.addArrangedSubview(avatar)
        let name = UILabel(text: orig.author.name, font: .systemFont(ofSize: 11.5, weight: .semibold), color: AppThemeUI.text)
        name.lineBreakMode = .byTruncatingTail
        head.addArrangedSubview(name)
        if !orig.author.pubTime.isEmpty {
            head.addArrangedSubview(UILabel(text: orig.author.pubTime, font: .systemFont(ofSize: 10.5), color: AppThemeUI.tertiary))
        }
        let headSpacer = UIView()
        headSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        head.addArrangedSubview(headSpacer)
        stack.addArrangedSubview(head)

        if !orig.text.isEmpty {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 3
            let label = UILabel()
            label.translatesAutoresizingMaskIntoConstraints = false
            label.numberOfLines = 6
            label.lineBreakMode = .byTruncatingTail
            label.textColor = AppThemeUI.text
            label.attributedText = NSAttributedString(
                string: orig.text,
                attributes: [
                    .font: UIFont.systemFont(ofSize: 12.5),
                    .paragraphStyle: paragraph,
                ]
            )
            stack.addArrangedSubview(label)
        }

        if let video = orig.attachment.video {
            let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: { [weak self] in
                guard let self else { return }
                self.onOpenVideo?(video, orig.author)
            })
            let coverHost = UIView()
            coverHost.translatesAutoresizingMaskIntoConstraints = false
            coverHost.isUserInteractionEnabled = false
            coverHost.layer.cornerRadius = 6
            coverHost.layer.cornerCurve = .continuous
            coverHost.clipsToBounds = true
            coverHost.backgroundColor = BiliUI.canvasAlt
            let cover = RemoteImageView()
            cover.placeholderIcon = "play.rectangle"
            cover.setImage(url: video.coverURL)
            coverHost.addFilling(cover)

            let info = UIStackView()
            info.axis = .vertical
            info.alignment = .leading
            info.spacing = 3
            info.translatesAutoresizingMaskIntoConstraints = false
            let title = UILabel(text: video.title, font: .systemFont(ofSize: 12, weight: .semibold), color: AppThemeUI.text, lines: 2)
            title.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(title)
            if !video.playText.isEmpty {
                info.addArrangedSubview(UILabel(text: "\(video.playText) 播放", font: .systemFont(ofSize: 10.5), color: AppThemeUI.tertiary))
            }
            info.setContentHuggingPriority(.defaultLow, for: .horizontal)

            let row = UIStackView(arrangedSubviews: [coverHost, info])
            row.axis = .horizontal
            row.alignment = .top
            row.spacing = 8
            row.translatesAutoresizingMaskIntoConstraints = false
            control.addFilling(row)
            NSLayoutConstraint.activate([
                coverHost.widthAnchor.constraint(equalToConstant: 110),
                coverHost.heightAnchor.constraint(equalTo: coverHost.widthAnchor, multiplier: 9.0 / 16.0),
            ])
            stack.addArrangedSubview(control)
        } else if !orig.attachment.pictures.isEmpty {
            stack.addArrangedSubview(DynamicImageGridView(pictures: orig.attachment.pictures, onSelect: onOpenImage))
        }

        return box
    }

    // MARK: 行动行（转发 / 评论 / 赞）

    private func makeActionBar() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 22
        row.translatesAutoresizingMaskIntoConstraints = false

        let forwardText = card.forwardCount > 0 ? MobileFormat.count(card.forwardCount) : "转发"
        let forward = makeActionControl(
            symbol: "arrowshape.turn.up.right",
            text: forwardText,
            color: AppThemeUI.secondary,
            onTap: { [weak self] in
                guard let self else { return }
                self.onShare?(self.webURL)
            }
        )
        row.addArrangedSubview(forward)

        let commentText = card.commentCount > 0 ? MobileFormat.count(card.commentCount) : "评论"
        let comment = makeActionControl(
            symbol: "text.bubble",
            text: commentText,
            color: AppThemeUI.secondary,
            onTap: { [weak self] in
                guard let self else { return }
                if let onComment = self.onComment {
                    onComment()
                } else {
                    self.onOpen?()
                }
            }
        )
        row.addArrangedSubview(comment)

        let likeText = card.likeCount > 0 ? MobileFormat.count(card.likeCount) : "点赞"
        let like = makeActionControl(
            symbol: card.isLiked ? "heart.fill" : "heart",
            text: likeText,
            color: card.isLiked ? AppThemeUI.brand : AppThemeUI.secondary,
            onTap: { [card] in
                Task { await MobileUIShell.shared.model.toggleDynamicLike(card) }
            }
        )
        row.addArrangedSubview(like)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)
        return row
    }

    private func makeActionControl(symbol: String, text: String, color: UIColor, onTap: @escaping () -> Void) -> DynamicHitControl {
        let control = DynamicHitControl(pressScale: nil, haptic: false, onTap: onTap)
        let icon = UIImageView(image: UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12.5, weight: .medium)
        ))
        icon.tintColor = color
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.isUserInteractionEnabled = false
        let label = UILabel(text: text, font: .systemFont(ofSize: 12.5, weight: .medium), color: color)
        label.isUserInteractionEnabled = false
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        control.addFilling(stack)
        return control
    }

    private func makeIconText(symbol: String, text: String, font: UIFont, color: UIColor) -> UIView {
        let icon = UIImageView(image: UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(font: font)
        ))
        icon.tintColor = color
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.isUserInteractionEnabled = false
        let label = UILabel(text: text, font: font, color: color)
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }
}
