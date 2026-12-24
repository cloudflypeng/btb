import UIKit

/// 动态详情卡（`MobileDynamicCardView` 的 UIKit 版，isDetail = true）。
///
/// 与动态流同一套卡片语言（规格 3.3）：上内边 16 / 下内边 18 + 底部 1pt 通栏发丝线、
/// 头行（36 头像 + 昵称 15 Semibold + 13 灰时间行 + 右侧分享）、正文 15 Regular 全文、
/// 16:9 封面（圆角 12 + 时长角标）/ 图片网格 / 番剧·直播·专栏卡、转发引用、
/// 行动行（转发 / 评论 / 赞，图标 16、间距 22，只有赞带数字）。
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
        backgroundColor = AppleUI.Role.background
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
        let hairline = FeedHairlineView()
        addSubview(hairline)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            hairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            hairline.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            stack.bottomAnchor.constraint(equalTo: hairline.topAnchor, constant: -18),
        ])

        stack.addArrangedSubview(makeHeader())
        if !card.text.isEmpty {
            stack.setCustomSpacing(12, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(makeTextLabel(card.text))
        }
        if let attachmentView = makeAttachment() {
            stack.setCustomSpacing(12, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(attachmentView)
        }
        if let orig = card.orig {
            stack.setCustomSpacing(12, after: stack.arrangedSubviews.last!)
            stack.addArrangedSubview(makeQuote(orig))
        }
        stack.setCustomSpacing(8, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(makeActionBar())
    }

    // MARK: 头部

    private func makeHeader() -> UIView {
        let share = FeedIconButton(
            symbol: "square.and.arrow.up",
            tint: AppleUI.Role.textTertiary,
            onTap: { [weak self] in
                guard let self else { return }
                self.onShare?(self.webURL)
            }
        )
        share.accessibilityLabel = "分享"

        var badge: UIView?
        if card.author.isTop {
            badge = DynamicBadgeView(
                text: "置顶",
                font: AppleUI.Semantic.badge,
                textColor: AppleUI.Role.brand,
                background: AppleUI.Role.brand.withAlphaComponent(0.12),
                cornerRadius: 8,
                horizontalPadding: 5,
                height: 16
            )
        }

        var metaParts: [String] = []
        let actionText = card.author.pubAction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !actionText.isEmpty { metaParts.append(actionText) }
        if !card.author.pubTime.isEmpty { metaParts.append(card.author.pubTime) }

        return FeedAuthorHeaderView(
            avatarURL: card.author.avatarURL,
            name: card.author.name,
            metaText: metaParts.joined(separator: " · "),
            badge: badge,
            trailing: share,
            onTapAuthor: authorTap()
        )
    }

    // MARK: 正文（详情页给全文）

    private func makeTextLabel(_ text: String) -> UILabel {
        let label = UILabel(
            text: text,
            font: AppleUI.font(AppleUI.Typeface.body),
            color: AppleUI.Role.textPrimary,
            lines: 0
        )
        label.lineBreakMode = .byWordWrapping
        return label
    }

    // MARK: 附件

    private func makeAttachment() -> UIView? {
        let attachment = card.attachment
        if let video = attachment.video {
            return makeVideoCover(video)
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

    private func makeVideoCover(_ video: DynamicVideoAttachment) -> UIView {
        let cover = FeedCoverView(url: video.coverURL, durationText: video.durationText)
        let playable = FeedTapControl(onTap: { [weak self] in
            guard let self else { return }
            self.onOpenVideo?(video, self.card.author)
        })
        playable.isAccessibilityElement = true
        playable.accessibilityLabel = video.title.isEmpty ? "视频" : video.title
        playable.accessibilityTraits = .button
        return cover.feedTappable(playable)
    }

    private func makeMediaCard(cover coverURL: URL?, badge: String, title: String, subtitle: String, onTap: (() -> Void)?) -> UIView {
        let container: UIView
        if let onTap {
            container = FeedTapControl(onTap: onTap)
        } else {
            container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
        }
        container.backgroundColor = AppleUI.Role.surface2
        container.layer.cornerRadius = AppleUI.Metric.coverRadius
        container.layer.cornerCurve = .continuous

        let cover = RemoteImageView()
        cover.placeholderIcon = "play.rectangle"
        cover.backgroundColor = AppleUI.Role.surface3
        cover.setImage(url: coverURL)
        cover.layer.cornerRadius = AppleUI.Metric.coverRadius
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.isUserInteractionEnabled = false

        let info = UIStackView()
        info.axis = .vertical
        info.alignment = .leading
        info.spacing = 4
        info.translatesAutoresizingMaskIntoConstraints = false

        if !badge.isEmpty {
            info.addArrangedSubview(UILabel(
                text: badge,
                font: AppleUI.Semantic.badge,
                color: AppleUI.Role.brand
            ))
        }
        let titleLabel = UILabel(
            text: title,
            font: AppleUI.Semantic.cardTitle,
            color: AppleUI.Role.textPrimary,
            lines: 2
        )
        titleLabel.lineBreakMode = .byTruncatingTail
        info.addArrangedSubview(titleLabel)
        if !subtitle.isEmpty {
            let subtitleLabel = UILabel(
                text: subtitle,
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textSecondary,
                lines: 2
            )
            subtitleLabel.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(subtitleLabel)
        }
        info.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [cover, info])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addFilling(row, insets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))

        NSLayoutConstraint.activate([
            cover.widthAnchor.constraint(equalToConstant: AppleUI.Metric.shelfCardW),
            cover.heightAnchor.constraint(equalToConstant: AppleUI.Metric.shelfCardH),
        ])
        return container
    }

    // MARK: 转发引用

    private func makeQuote(_ orig: DynamicOriginal) -> UIView {
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = AppleUI.Role.surface2
        box.layer.cornerRadius = AppleUI.Metric.coverRadius
        box.layer.cornerCurve = .continuous

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addFilling(stack, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))

        let head = UIStackView()
        head.axis = .horizontal
        head.alignment = .center
        head.spacing = 6
        head.translatesAutoresizingMaskIntoConstraints = false
        head.addArrangedSubview(AvatarImageView(url: orig.author.avatarURL, size: 20))
        let name = UILabel(
            text: orig.author.name,
            font: AppleUI.semanticFont(.subheadline, weight: .semibold),
            color: AppleUI.Role.textPrimary
        )
        name.lineBreakMode = .byTruncatingTail
        head.addArrangedSubview(name)
        if !orig.author.pubTime.isEmpty {
            head.addArrangedSubview(UILabel(
                text: orig.author.pubTime,
                font: AppleUI.Semantic.meta,
                color: AppleUI.Role.textSecondary
            ))
        }
        let headSpacer = UIView()
        headSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        head.addArrangedSubview(headSpacer)
        stack.addArrangedSubview(head)

        if !orig.text.isEmpty {
            stack.addArrangedSubview(UILabel(
                text: orig.text,
                font: AppleUI.font(AppleUI.Typeface.body),
                color: AppleUI.Role.textPrimary,
                lines: 6
            ))
        }

        if let video = orig.attachment.video {
            let control = FeedTapControl(onTap: { [weak self] in
                guard let self else { return }
                self.onOpenVideo?(video, orig.author)
            })
            control.isAccessibilityElement = true
            control.accessibilityLabel = video.title.isEmpty ? "视频" : video.title
            control.accessibilityTraits = .button

            let coverHost = FeedCoverView(url: video.coverURL, durationText: video.durationText)
            coverHost.translatesAutoresizingMaskIntoConstraints = false

            let info = UIStackView()
            info.axis = .vertical
            info.alignment = .leading
            info.spacing = 4
            info.translatesAutoresizingMaskIntoConstraints = false
            let title = UILabel(
                text: video.title,
                font: AppleUI.Semantic.cardTitle,
                color: AppleUI.Role.textPrimary,
                lines: 2
            )
            title.lineBreakMode = .byTruncatingTail
            info.addArrangedSubview(title)
            if !video.playText.isEmpty {
                info.addArrangedSubview(UILabel(
                    text: "\(video.playText) 播放",
                    font: AppleUI.Semantic.meta,
                    color: AppleUI.Role.textSecondary
                ))
            }
            info.setContentHuggingPriority(.defaultLow, for: .horizontal)

            let row = UIStackView(arrangedSubviews: [coverHost, info])
            row.axis = .horizontal
            row.alignment = .top
            row.spacing = 12
            row.translatesAutoresizingMaskIntoConstraints = false
            control.addFilling(row)
            NSLayoutConstraint.activate([
                coverHost.widthAnchor.constraint(equalToConstant: AppleUI.Metric.shelfCardW),
            ])
            stack.addArrangedSubview(control)
        } else if !orig.attachment.pictures.isEmpty {
            stack.addArrangedSubview(DynamicImageGridView(pictures: orig.attachment.pictures, onSelect: onOpenImage))
        }

        return box
    }

    // MARK: 行动行（转发 / 评论 / 赞；只有赞带数字）

    private func makeActionBar() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 22
        row.translatesAutoresizingMaskIntoConstraints = false

        let forward = FeedIconButton(
            symbol: "arrow.up.right",
            tint: AppleUI.Role.textSecondary,
            onTap: { [weak self] in
                guard let self else { return }
                self.onShare?(self.webURL)
            }
        )
        forward.accessibilityLabel = card.forwardCount > 0 ? "转发 \(card.forwardCount)" : "转发"
        row.addArrangedSubview(forward)

        let comment = FeedIconButton(
            symbol: "message",
            tint: AppleUI.Role.textSecondary,
            onTap: { [weak self] in
                guard let self else { return }
                if let onComment = self.onComment {
                    onComment()
                } else {
                    self.onOpen?()
                }
            }
        )
        comment.accessibilityLabel = "评论 \(card.commentCount)"
        row.addArrangedSubview(comment)

        let like = FeedIconButton(
            symbol: card.isLiked ? "heart.fill" : "heart",
            text: MobileFormat.count(card.likeCount),
            tint: card.isLiked ? AppleUI.Role.brand : AppleUI.Role.textSecondary,
            onTap: { [card] in
                Task { await MobileUIShell.shared.model.toggleDynamicLike(card) }
            }
        )
        like.accessibilityLabel = card.isLiked ? "已赞" : "赞 \(card.likeCount)"
        row.addArrangedSubview(like)

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        row.addArrangedSubview(spacer)

        let wrapper = UIView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addFilling(row)
        return wrapper
    }
}
