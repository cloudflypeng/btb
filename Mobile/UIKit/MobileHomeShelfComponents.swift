import UIKit

// MARK: - 通用货架 / Hero 组件
//
// 这一套是「首页 + 后续动态页 / 消息页 / 相关推荐」共用的货架组件：
// 令牌取自 `AppleUI.Role` / `AppleUI.Metric` / `AppleUI.Semantic`，
// 不含任何一次性页面逻辑。

// MARK: 货架卡样式

/// 货架卡的两种形态。
enum ShelfStyle {
    /// 标准卡：封面 + 标题一行。
    case standard
    /// 榜单卡：封面 + 序号徽章 + 标题一行 + 「UP 名 · 播放量」一行。
    case ranked

    /// 卡的总高（封面 84 + 标题 + 可选 meta 行）。
    var cardHeight: CGFloat {
        let title = ceil(AppleUI.Semantic.cardTitle.lineHeight)
        switch self {
        case .standard:
            return AppleUI.Metric.shelfCardH + 6 + title
        case .ranked:
            return AppleUI.Metric.shelfCardH + 6 + title + 2 + ceil(AppleUI.Semantic.meta.lineHeight)
        }
    }

    var showsMeta: Bool {
        if case .ranked = self { return true }
        return false
    }
}

// MARK: 时长角标

/// 时长角标：黑 55%、圆角 4、内边距 2/6、11 Medium 白字。
final class ShelfDurationBadgeView: UIView {
    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = UIColor.black.withAlphaComponent(0.55)
        layer.cornerRadius = 4
        layer.cornerCurve = .continuous
        let label = UILabel(
            text: text,
            font: AppleUI.Semantic.badge,
            color: .white
        )
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
        ])
        isAccessibilityElement = true
        accessibilityLabel = "时长 \(text)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: 序号徽章

/// 序号徽章：20×20、圆角 6、白字 12 Bold。
/// 1 品牌粉 / 2 橙 #FF8A3D / 3 蓝 #3E8BFF。
final class ShelfRankBadgeView: UIView {
    init(rank: Int, size: CGFloat = 20) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        layer.cornerRadius = 6
        layer.cornerCurve = .continuous
        switch rank {
        case 1: backgroundColor = AppleUI.Role.brand
        case 2: backgroundColor = UIColor(hex: 0xFF8A3D)
        default: backgroundColor = UIColor(hex: 0x3E8BFF)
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

// MARK: 货架卡

/// 货架卡：150 宽、封面 16:9 圆角 12（右下时长角标、左上可选序号徽章）
/// → 标题 15 Medium 一行截断 → 可选「UP 名 · 播放量」13 灰。
final class ShelfVideoCardView: UIView {
    private let cover = UIView()
    private let titleLabel: UILabel
    private let metaLabel: UILabel

    init(entry: MobileHomeEntry, style: ShelfStyle) {
        titleLabel = UILabel(
            text: entry.video.title,
            font: AppleUI.Semantic.cardTitle,
            color: AppleUI.Role.textPrimary,
            lines: 1
        )
        metaLabel = UILabel(
            text: entry.subtitle,
            font: AppleUI.Semantic.meta,
            color: AppleUI.Role.textSecondary,
            lines: 1
        )
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.isUserInteractionEnabled = false
        cover.layer.cornerRadius = AppleUI.Metric.coverRadius
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.backgroundColor = AppleUI.Role.surface3
        let image = RemoteImageView()
        image.setImage(url: entry.video.coverURL)
        cover.addFilling(image)
        addSubview(cover)

        let duration = MobileFormat.durationText(entry.video.durationText)
        if !duration.isEmpty {
            let badge = ShelfDurationBadgeView(text: duration)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -4),
                badge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -4),
            ])
        }
        if style == .ranked, let rank = entry.rank, rank <= 3 {
            let badge = ShelfRankBadgeView(rank: rank)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 4),
                badge.topAnchor.constraint(equalTo: cover.topAnchor, constant: 4),
            ])
        }

        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isUserInteractionEnabled = false
        addSubview(titleLabel)

        metaLabel.lineBreakMode = .byTruncatingTail
        metaLabel.bindProfile(mid: entry.video.ownerMid, name: entry.video.ownerName, avatarURL: entry.video.ownerFaceURL, bvid: entry.video.bvid)
        metaLabel.isHidden = !style.showsMeta
        addSubview(metaLabel)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: AppleUI.Metric.shelfCardW),

            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.heightAnchor.constraint(equalToConstant: AppleUI.Metric.shelfCardH),

            titleLabel.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            metaLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            metaLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 货架卡的 collection cell。
final class ShelfVideoCardCell: UICollectionViewCell {
    static let reuseID = "ShelfVideoCardCell"
    private var card: ShelfVideoCardView?

    override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(entry: MobileHomeEntry, style: ShelfStyle) {
        card?.removeFromSuperview()
        let view = ShelfVideoCardView(entry: entry, style: style)
        contentView.addFilling(view)
        card = view
    }
}

// MARK: 登录引导卡

/// 货架里的登录引导卡：头像位 + 一句说明 + 粉色「登录」胶囊。
final class ShelfLoginPromptCardView: UIView {
    init(onLogin: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.surface2
        layer.cornerRadius = AppleUI.Metric.coverRadius
        layer.cornerCurve = .continuous

        let avatar = AvatarImageView(url: nil, size: 30)
        let label = UILabel(
            text: "登录后查看关注更新",
            font: AppleUI.Semantic.meta,
            color: AppleUI.Role.textSecondary,
            lines: 1,
            alignment: .center
        )
        label.lineBreakMode = .byTruncatingTail

        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle("登录", for: .normal)
        button.setTitleColor(AppleUI.Role.onBrand, for: .normal)
        button.titleLabel?.font = AppleUI.Semantic.meta
        button.backgroundColor = AppleUI.Role.brand
        button.layer.cornerRadius = 13
        button.layer.cornerCurve = .continuous
        button.clipsToBounds = true
        button.addAction(UIAction { _ in onLogin() }, for: .touchUpInside)
        button.accessibilityLabel = "登录"
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 56),
            button.heightAnchor.constraint(equalToConstant: 26),
        ])

        let stack = UIStackView(arrangedSubviews: [avatar, label, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: AppleUI.Metric.shelfCardW),
            heightAnchor.constraint(equalToConstant: ShelfStyle.standard.cardHeight),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: 分区标题行

/// 分区标题行：左 17 Semibold 标题，右「查看全部 ›」（系统蓝 15 + chevron.right 12），整行高 44。
final class ShelfSectionHeaderView: UIControl {
    var onOpenAll: (() -> Void)?

    init(title: String, showsAction: Bool = true) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel(
            text: title,
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary
        )
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        titleLabel.isUserInteractionEnabled = false
        addSubview(titleLabel)

        let actionLabel = UILabel(
            text: "查看全部",
            font: AppleUI.Semantic.link,
            color: AppleUI.Role.link
        )
        actionLabel.isHidden = !showsAction
        actionLabel.isUserInteractionEnabled = false
        addSubview(actionLabel)

        let chevron = UIImageView(image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        ))
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = AppleUI.Role.link
        chevron.contentMode = .center
        chevron.isHidden = !showsAction
        chevron.isUserInteractionEnabled = false
        addSubview(chevron)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: AppleUI.Metric.hitArea),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            actionLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            actionLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            chevron.trailingAnchor.constraint(equalTo: trailingAnchor),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
        ])

        addAction(UIAction { [weak self] _ in self?.onOpenAll?() }, for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: 货架布局

/// 横向内容的 compositional layout 工厂。
///
/// 横向滚动一律用「正交滚动」（纵向 collection view 里的横向 section）：
/// 卡片 / Hero 页直接作为外层 collection view 的 cell，不再把横向 collection view
/// 嵌进 cell 里（那样外层会抢走 pan 手势，内层滑不动）。
enum ShelfLayout {
    /// 横向货架 section：固定宽 group，每张卡一组，不吸附、惯性滑动。
    static func horizontalSection(
        itemWidth: CGFloat = AppleUI.Metric.shelfCardW,
        itemHeight: CGFloat,
        spacing: CGFloat = AppleUI.Metric.cardSpacing,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(
            top: 0,
            leading: AppleUI.Metric.pageMargin,
            bottom: 0,
            trailing: AppleUI.Metric.pageMargin
        )
    ) -> NSCollectionLayoutSection {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        ))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(itemWidth),
                heightDimension: .absolute(itemHeight)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .continuous
        section.interGroupSpacing = spacing
        section.contentInsets = insets
        return section
    }

    /// 独立横向货架布局（详情页相关推荐等页面）。
    static func horizontalShelf(
        itemWidth: CGFloat = AppleUI.Metric.shelfCardW,
        itemHeight: CGFloat,
        spacing: CGFloat = AppleUI.Metric.cardSpacing,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(
            top: 0,
            leading: AppleUI.Metric.pageMargin,
            bottom: 0,
            trailing: AppleUI.Metric.pageMargin
        )
    ) -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout(section: horizontalSection(
            itemWidth: itemWidth,
            itemHeight: itemHeight,
            spacing: spacing,
            insets: insets
        ))
    }

    /// Hero 轮播 section：横向正交滚动 + 按组吸附（一屏一张，手指拖动切页，无箭头）。
    static func heroSection(height: CGFloat) -> NSCollectionLayoutSection {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        ))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(height)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .groupPaging
        return section
    }

    /// 独立 Hero 轮播布局。
    static func heroCarousel(height: CGFloat) -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout(section: heroSection(height: height))
    }
}

// MARK: Hero 卡

/// Hero 卡（16:9 全宽出血）：封面 + 底部渐变遮罩（最多盖住画面 42%，不压主体 /
/// 封面的美术字）→ 遮罩内标题 22 Bold 白 + 上下文一行 → 下方按钮行（播放 + 更多）。
/// 分页点由外层 collection view 的独立 section 渲染，这里不放任何滚动容器。
/// hero 长按系统菜单的项：不感兴趣 / 举报 / 稍后再看。
enum HeroMenuAction {
    case notInterested
    case report
    case watchLater
}

final class HeroSlideView: UIView {
    /// 封面高度相对宽度的比例。
    static let artworkRatio: CGFloat = 9.0 / 16.0
    /// 标题行高（22 粗，规格 §15）。
    static let titleLineHeight: CGFloat = 27

    /// 标题两行放不下就按一行算，用来定文字块高度。
    static func titleHeight(for title: String, width: CGFloat) -> CGFloat {
        let available = max(1, width - AppleUI.Metric.pageMargin * 2)
        let bounds = (title as NSString).boundingRect(
            with: CGSize(width: available, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: AppleUI.semanticFont(.title2, weight: .bold)],
            context: nil
        )
        return ceil(bounds.height) > titleLineHeight + 1 ? titleLineHeight * 2 : titleLineHeight
    }

    /// Hero 单页总高：画面 + 10 + 标题 + 4 + 上下文 18（规格 §15）。
    static func totalHeight(forWidth width: CGFloat, titleHeight: CGFloat) -> CGFloat {
        width * artworkRatio + 10 + titleHeight + 4 + 18
    }

    /// 长按系统菜单选中的动作。
    var onMenuAction: ((HeroMenuAction) -> Void)?

    private let artwork = UIView()
    /// 封面底缘的模糊渐隐，过渡到页面底色。
    private let blurFade = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let blurMask = CAGradientLayer()
    private let edgeFade = CAGradientLayer()

    init(entry: MobileHomeEntry, onPlay: @escaping () -> Void, onMore: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        clipsToBounds = true

        // 封面：16:9 全宽出血，不圆角，画面上不放任何文字和遮罩。
        artwork.translatesAutoresizingMaskIntoConstraints = false
        artwork.backgroundColor = AppleUI.Role.surface3
        artwork.clipsToBounds = true
        addSubview(artwork)

        let image = RemoteImageView()
        image.setImage(url: entry.video.coverURL)
        artwork.addFilling(image)

        // 封面底缘的模糊渐隐：越靠下越糊，最底边再往页面底色过渡。
        blurFade.translatesAutoresizingMaskIntoConstraints = false
        blurFade.isUserInteractionEnabled = false
        blurFade.clipsToBounds = true
        // §15：locations [0, 0.55, 1]，alpha [0, 0.35, 1] —— 前 55% 基本不糊。
        blurMask.colors = [
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.withAlphaComponent(0.35).cgColor,
            UIColor.black.withAlphaComponent(1).cgColor,
        ]
        blurMask.locations = [0, 0.55, 1]
        blurMask.startPoint = CGPoint(x: 0.5, y: 0)
        blurMask.endPoint = CGPoint(x: 0.5, y: 1)
        blurFade.layer.mask = blurMask
        artwork.addSubview(blurFade)

        // §15：页面底色渐隐 locations [0.35, 1]，最后 8pt 是纯页面底色。
        let bgCap: CGFloat = UITraitCollection.current.userInterfaceStyle == .dark ? 0.9 : 0.85
        edgeFade.colors = [
            AppleUI.bg.withAlphaComponent(0).cgColor,
            AppleUI.bg.withAlphaComponent(bgCap).cgColor,
            AppleUI.bg.cgColor,
            AppleUI.bg.cgColor,
        ]
        edgeFade.locations = [0, 0.35, 0.875, 1]
        edgeFade.startPoint = CGPoint(x: 0.5, y: 0)
        edgeFade.endPoint = CGPoint(x: 0.5, y: 1)
        artwork.layer.addSublayer(edgeFade)

        // 标题：22 粗，最多 2 行，放在画面下方。
        let title = UILabel(
            text: entry.video.title,
            font: AppleUI.semanticFont(.title2, weight: .bold),
            color: AppleUI.label,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail
        title.isUserInteractionEnabled = false
        title.setContentHuggingPriority(.required, for: .vertical)
        title.setContentCompressionResistancePriority(.required, for: .vertical)
        addSubview(title)

        // 上下文：UP 名 · 多久前
        let owner = entry.video.ownerName.isEmpty ? "未知 UP 主" : entry.video.ownerName
        let ago = entry.video.publishedAgoText
        let context = UILabel(
            text: ago.isEmpty ? owner : "\(owner) · \(ago)",
            font: AppleUI.Semantic.meta,
            color: AppleUI.label2
        )
        context.lineBreakMode = .byTruncatingTail
        context.bindProfile(mid: entry.video.ownerMid, name: entry.video.ownerName, avatarURL: entry.video.ownerFaceURL, bvid: entry.video.bvid)
        addSubview(context)

        NSLayoutConstraint.activate([
            artwork.topAnchor.constraint(equalTo: topAnchor),
            artwork.leadingAnchor.constraint(equalTo: leadingAnchor),
            artwork.trailingAnchor.constraint(equalTo: trailingAnchor),
            artwork.heightAnchor.constraint(equalTo: artwork.widthAnchor, multiplier: Self.artworkRatio),

            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            title.topAnchor.constraint(equalTo: artwork.bottomAnchor, constant: 10),
            title.heightAnchor.constraint(equalToConstant: Self.titleHeight(for: entry.video.title, width: UIScreen.main.bounds.width)),

            context.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            context.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            context.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            context.heightAnchor.constraint(equalToConstant: 18),

            context.bottomAnchor.constraint(equalTo: bottomAnchor),

            blurFade.leadingAnchor.constraint(equalTo: artwork.leadingAnchor),
            blurFade.trailingAnchor.constraint(equalTo: artwork.trailingAnchor),
            blurFade.bottomAnchor.constraint(equalTo: artwork.bottomAnchor),
            blurFade.heightAnchor.constraint(equalToConstant: 64),
        ])

        isAccessibilityElement = false
        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blurMask.frame = blurFade.bounds
        let band: CGFloat = 64
        edgeFade.frame = CGRect(
            x: 0,
            y: artwork.bounds.height - band,
            width: artwork.bounds.width,
            height: band
        )
        CATransaction.commit()
    }
}

extension HeroSlideView: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let later = UIAction(title: "稍后再看", image: UIImage(systemName: "clock")) { _ in
                self?.onMenuAction?(.watchLater)
            }
            let notInterested = UIAction(title: "不感兴趣", image: UIImage(systemName: "hand.thumbsdown")) { _ in
                self?.onMenuAction?(.notInterested)
            }
            let report = UIAction(title: "举报", image: UIImage(systemName: "flag"), attributes: .destructive) { _ in
                self?.onMenuAction?(.report)
            }
            return UIMenu(title: "", children: [later, notInterested, report])
        }
    }
}

/// Hero 的粉色「播放」按钮：高 40、圆角 12、play 图标 + 文字 16 Semibold。
final class HeroPlayButton: UIControl {
    init(title: String, onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = AppleUI.Role.brand
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous

        let icon = UIImageView(image: UIImage(
            systemName: "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = AppleUI.Role.onBrand
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        addSubview(icon)

        let label = UILabel(
            text: title,
            font: AppleUI.semanticFont(.callout, weight: .semibold),
            color: AppleUI.Role.onBrand
        )
        label.isUserInteractionEnabled = false
        addSubview(label)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),

            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityLabel = "播放"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Hero 的圆形「更多」按钮：40 圆、半透明黑底、ellipsis 图标。
final class HeroMoreButton: UIControl {
    init(onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.28)
        layer.cornerRadius = 20
        layer.cornerCurve = .continuous

        let icon = UIImageView(image: UIImage(
            systemName: "ellipsis",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = .white
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.heightAnchor.constraint(equalToConstant: 20),
        ])

        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityLabel = "更多"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: Hero 页 cell + 分页点

/// Hero 轮播的单页 cell（外层 collection view 的正交 `.groupPaging` section 直接用它）。
final class HeroSlideCell: UICollectionViewCell {
    static let reuseID = "HeroSlideCell"
    private var slide: HeroSlideView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(
        entry: MobileHomeEntry,
        onPlay: @escaping () -> Void,
        onMore: @escaping () -> Void,
        onMenu: @escaping (HeroMenuAction) -> Void
    ) {
        slide?.removeFromSuperview()
        let view = HeroSlideView(entry: entry, onPlay: onPlay, onMore: onMore)
        view.onMenuAction = onMenu
        contentView.addFilling(view)
        slide = view
    }
}

/// Hero 分页点：6pt 圆点、间距 6、居中，当前项品牌粉。
/// 页数与当前页由外层 collection view 的 hero 正交滚动位置驱动。
final class HeroDotsView: UIView {
    private let stack = UIStackView()
    private var dotViews: [UIView] = []
    private var displayedCount = 0
    private var displayedPage = 0

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(count: Int, currentPage: Int) {
        if count != displayedCount {
            displayedCount = count
            stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            dotViews = (0..<count).map { _ in
                let dot = UIView()
                dot.translatesAutoresizingMaskIntoConstraints = false
                dot.layer.cornerRadius = 3
                dot.layer.cornerCurve = .continuous
                NSLayoutConstraint.activate([
                    dot.widthAnchor.constraint(equalToConstant: 6),
                    dot.heightAnchor.constraint(equalToConstant: 6),
                ])
                stack.addArrangedSubview(dot)
                return dot
            }
        }
        displayedPage = currentPage
        for (i, dot) in dotViews.enumerated() {
            dot.backgroundColor = i == currentPage ? AppleUI.Role.brand : AppleUI.Role.textTertiary
        }
    }
}

/// 承载分页点的 cell（首页 hero 后的独立 section）。
final class HeroDotsCell: UICollectionViewCell {
    static let reuseID = "HeroDotsCell"
    let dots = HeroDotsView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addFilling(dots)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 独立横向货架（详情页相关推荐等）

/// 独立横向货架：正交 `.continuous` 滚动，卡宽 150、间距 12、左右边距 20，不吸附、惯性滑动。
/// 只用于外层是普通 UIScrollView 的页面；首页直接用外层 collection view 的货架 section。
final class ShelfRailView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private let collectionView: UICollectionView
    private var entries: [MobileHomeEntry] = []
    private var style: ShelfStyle = .standard
    private var showsLoginPrompt = false

    var onSelect: ((MobileHomeEntry) -> Void)?
    var onLogin: (() -> Void)?

    init() {
        let collectionView = UICollectionView(
            frame: .zero,
            collectionViewLayout: ShelfLayout.horizontalShelf(itemHeight: ShelfStyle.standard.cardHeight)
        )
        self.collectionView = collectionView
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(ShelfVideoCardCell.self, forCellWithReuseIdentifier: ShelfVideoCardCell.reuseID)
        collectionView.register(ShelfLoginPromptCell.self, forCellWithReuseIdentifier: ShelfLoginPromptCell.reuseID)
        addFilling(collectionView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 设置货架内容：`showsLoginPrompt` 为真时只显示登录引导卡。
    func configure(entries: [MobileHomeEntry], style: ShelfStyle, showsLoginPrompt: Bool) {
        self.entries = entries
        self.style = style
        self.showsLoginPrompt = showsLoginPrompt
        collectionView.setCollectionViewLayout(
            ShelfLayout.horizontalShelf(itemHeight: style.cardHeight),
            animated: false
        )
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        showsLoginPrompt ? 1 : entries.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        if showsLoginPrompt {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ShelfLoginPromptCell.reuseID,
                for: indexPath
            ) as! ShelfLoginPromptCell
            cell.configure(onLogin: { [weak self] in self?.onLogin?() })
            return cell
        }
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ShelfVideoCardCell.reuseID,
            for: indexPath
        ) as! ShelfVideoCardCell
        let entry = entries[indexPath.item]
        cell.configure(entry: entry, style: style)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard !showsLoginPrompt else { return }
        onSelect?(entries[indexPath.item])
    }
}

/// 登录引导卡的 cell。
final class ShelfLoginPromptCell: UICollectionViewCell {
    static let reuseID = "ShelfLoginPromptCell"
    private var prompt: ShelfLoginPromptCardView?

    override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(onLogin: @escaping () -> Void) {
        prompt?.removeFromSuperview()
        let view = ShelfLoginPromptCardView(onLogin: onLogin)
        contentView.addFilling(view)
        prompt = view
    }
}

/// 分区标题行的 cell。
final class ShelfHeaderCell: UICollectionViewCell {
    static let reuseID = "ShelfHeaderCell"
    private var header: ShelfSectionHeaderView?

    override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String, onOpenAll: @escaping () -> Void) {
        header?.removeFromSuperview()
        let view = ShelfSectionHeaderView(title: title)
        view.onOpenAll = onOpenAll
        contentView.addFilling(
            view,
            insets: UIEdgeInsets(top: 0, left: AppleUI.Metric.pageMargin, bottom: 0, right: AppleUI.Metric.pageMargin)
        )
        header = view
    }
}

// MARK: - 列表行（分区二级页）

/// 单列列表行：左侧封面 168 宽 16:9 圆角 12（右下时长角标）
/// → 右侧标题 15 Medium 最多 2 行 → 下方 UP 名 13 灰（榜单类再加播放量）。
/// （行内容抽成 `VideoListRowView`，列表页与热门榜共用同一套行样式。）
final class VideoListRowView: UIView {

    private let cover = UIView()
    private let titleLabel: UILabel
    private let metaLabel: UILabel

    override init(frame: CGRect) {
        titleLabel = UILabel(
            text: nil,
            font: AppleUI.Semantic.cardTitle,
            color: AppleUI.Role.textPrimary,
            lines: 2
        )
        metaLabel = UILabel(
            text: nil,
            font: AppleUI.Semantic.meta,
            color: AppleUI.Role.textSecondary,
            lines: 1
        )
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false

        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.layer.cornerRadius = AppleUI.Metric.coverRadius
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.backgroundColor = AppleUI.Role.surface3
        addSubview(cover)

        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        metaLabel.lineBreakMode = .byTruncatingTail
        addSubview(metaLabel)

        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            cover.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            cover.widthAnchor.constraint(equalToConstant: AppleUI.Metric.listCoverW),
            cover.heightAnchor.constraint(equalToConstant: AppleUI.Metric.listCoverW * 9.0 / 16.0),

            titleLabel.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.topAnchor.constraint(equalTo: cover.topAnchor),

            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 填内容。`rank` 不为 nil 时在封面左上角放序号徽章（前三名）。
    func configure(entry: MobileHomeEntry, showsViewCount: Bool, rank: Int? = nil) {
        let image = RemoteImageView()
        image.setImage(url: entry.video.coverURL)
        cover.subviews.forEach { $0.removeFromSuperview() }
        cover.addFilling(image)

        let duration = MobileFormat.durationText(entry.video.durationText)
        if !duration.isEmpty {
            let badge = ShelfDurationBadgeView(text: duration)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -4),
                badge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -4),
            ])
        }
        if let rank, rank <= 3 {
            let badge = ShelfRankBadgeView(rank: rank, size: 20)
            cover.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 4),
                badge.topAnchor.constraint(equalTo: cover.topAnchor, constant: 4),
            ])
        }

        titleLabel.text = entry.video.title
        let owner = entry.video.ownerName.isEmpty ? "未知 UP 主" : entry.video.ownerName
        metaLabel.text = showsViewCount ? "\(owner) · \(entry.viewText)" : owner
        metaLabel.bindProfile(mid: entry.video.ownerMid, name: entry.video.ownerName, avatarURL: entry.video.ownerFaceURL, bvid: entry.video.bvid)
    }
}

/// 单列列表行的 cell（承载 `VideoListRowView`）。
final class VideoListRowCell: UICollectionViewCell {
    static let reuseID = "VideoListRowCell"

    private let row = VideoListRowView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addFilling(row)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(entry: MobileHomeEntry, showsViewCount: Bool, rank: Int? = nil) {
        row.configure(entry: entry, showsViewCount: showsViewCount, rank: rank)
    }
}
