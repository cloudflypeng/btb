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
        metaLabel.isUserInteractionEnabled = false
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

/// 货架 / 列表的 compositional layout 工厂。
enum ShelfLayout {
    /// 横向货架：卡宽 150、卡间距 12、左右边距 20、不吸附、惯性滑动。
    ///
    /// 用「正交滚动」（section 在纵向容器里横向滚动）+ 固定宽 group：
    /// group 会被重复使用，每张卡一组，这是横向货架的标准做法。
    static func horizontalShelf(itemHeight: CGFloat) -> UICollectionViewCompositionalLayout {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        ))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(AppleUI.Metric.shelfCardW),
                heightDimension: .absolute(itemHeight)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .continuous
        section.interGroupSpacing = AppleUI.Metric.cardSpacing
        section.contentInsets = NSDirectionalEdgeInsets(
            top: 0,
            leading: AppleUI.Metric.pageMargin,
            bottom: 0,
            trailing: AppleUI.Metric.pageMargin
        )
        return UICollectionViewCompositionalLayout(section: section)
    }

    /// Hero 轮播：纵向滚动的容器里，section 横向正交滚动 + 按组吸附（一屏一张）。
    static func heroCarousel() -> UICollectionViewCompositionalLayout {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        ))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .fractionalHeight(1)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .groupPaging
        return UICollectionViewCompositionalLayout(section: section)
    }
}

// MARK: Hero 卡

/// Hero 卡（画面在上、文字在下，Apple TV iOS 的做法）：
/// 封面（16:9、圆角 12、左右留 20 边距）→ 下方标题 22 Bold（最多 2 行）
/// → 上下文一行（UP 名 · 多久前）→ 按钮行（播放 + 更多）。
/// 文字不再压在封面上，任何封面都不会撞。
final class HeroSlideView: UIView {
    /// 封面高度相对宽度的比例。
    static let artworkRatio: CGFloat = 9.0 / 16.0

    init(entry: MobileHomeEntry, onPlay: @escaping () -> Void, onMore: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        clipsToBounds = false

        // 封面：16:9 全宽出血，不圆角、不压字。
        let artwork = UIView()
        artwork.translatesAutoresizingMaskIntoConstraints = false
        artwork.backgroundColor = AppleUI.Role.surface3
        artwork.clipsToBounds = true
        addSubview(artwork)

        let image = RemoteImageView()
        image.setImage(url: entry.video.coverURL)
        artwork.addFilling(image)

        // 标题
        let title = UILabel(
            text: entry.video.title,
            font: AppleUI.Semantic.heroTitle,
            color: AppleUI.Role.textPrimary,
            lines: 2
        )
        title.lineBreakMode = .byTruncatingTail
        title.isUserInteractionEnabled = false
        addSubview(title)

        // 上下文：UP 名 · 多久前
        let owner = entry.video.ownerName.isEmpty ? "未知 UP 主" : entry.video.ownerName
        let ago = entry.video.publishedAgoText
        let context = UILabel(
            text: ago.isEmpty ? owner : "\(owner) · \(ago)",
            font: AppleUI.Semantic.meta,
            color: AppleUI.Role.textSecondary
        )
        context.lineBreakMode = .byTruncatingTail
        context.isUserInteractionEnabled = false
        addSubview(context)

        let play = HeroPlayButton(title: "播放") { onPlay() }
        addSubview(play)

        let more = HeroMoreButton { onMore() }
        addSubview(more)

        NSLayoutConstraint.activate([
            artwork.topAnchor.constraint(equalTo: topAnchor),
            artwork.leadingAnchor.constraint(equalTo: leadingAnchor),
            artwork.trailingAnchor.constraint(equalTo: trailingAnchor),
            artwork.heightAnchor.constraint(equalTo: artwork.widthAnchor, multiplier: Self.artworkRatio),

            title.topAnchor.constraint(equalTo: artwork.bottomAnchor, constant: 12),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            title.heightAnchor.constraint(lessThanOrEqualToConstant: 56),

            context.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            context.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            context.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AppleUI.Metric.pageMargin),

            play.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AppleUI.Metric.pageMargin),
            play.topAnchor.constraint(equalTo: context.bottomAnchor, constant: 10),
            play.heightAnchor.constraint(equalToConstant: 40),
            play.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),

            more.leadingAnchor.constraint(equalTo: play.trailingAnchor, constant: 10),
            more.centerYAnchor.constraint(equalTo: play.centerYAnchor),
            more.heightAnchor.constraint(equalToConstant: 40),
            more.widthAnchor.constraint(equalToConstant: 40),
        ])

        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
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

// MARK: Hero 轮播

/// Hero 轮播：横向可滑动、一屏一张（snap），下方 6pt 分页点（当前项品牌粉）。
final class HeroCarouselView: UIView {
    private(set) var collectionView: UICollectionView!
    private let dotsStack = UIStackView()
    private var dotViews: [UIView] = []
    private var entries: [MobileHomeEntry] = []
    var onPlay: ((MobileHomeEntry) -> Void)?
    var onMore: ((MobileHomeEntry) -> Void)?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: HeroCarouselView.makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.isPagingEnabled = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(HeroSlideCell.self, forCellWithReuseIdentifier: HeroSlideCell.reuseID)
        addSubview(collectionView)

        dotsStack.axis = .horizontal
        dotsStack.spacing = 6
        dotsStack.alignment = .center
        dotsStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dotsStack)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor),
            collectionView.heightAnchor.constraint(equalTo: collectionView.widthAnchor, multiplier: 9.0 / 16.0, constant: 156),

            dotsStack.topAnchor.constraint(equalTo: collectionView.bottomAnchor, constant: 6),
            dotsStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            dotsStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            dotsStack.heightAnchor.constraint(equalToConstant: 8),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        collectionView.yieldHorizontalGestureToInnerScroll()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 一屏一张：item 宽度等于可视宽度。
        if let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            layout.itemSize = collectionView.bounds.size
        }
    }

    /// hero 用 flow layout + 分页：一屏一张，横向滑动切页。
    static func makeLayout() -> UICollectionViewFlowLayout {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = .zero
        return layout
    }

    func configure(entries: [MobileHomeEntry]) {
        self.entries = entries
        rebuildDots()
        collectionView.reloadData()
        if !entries.isEmpty {
            collectionView.setContentOffset(CGPoint(x: 0, y: 0), animated: false)
        }
    }

    private func rebuildDots() {
        dotsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        dotViews = []
        for _ in entries.indices {
            let dot = UIView()
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.layer.cornerRadius = 3
            dot.layer.cornerCurve = .continuous
            dot.backgroundColor = AppleUI.Role.textTertiary
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 6),
                dot.heightAnchor.constraint(equalToConstant: 6),
            ])
            dotsStack.addArrangedSubview(dot)
            dotViews.append(dot)
        }
        updateDots(index: 0)
    }

    private func updateDots(index: Int) {
        for (i, dot) in dotViews.enumerated() {
            dot.backgroundColor = i == index ? AppleUI.Role.brand : AppleUI.Role.textTertiary
        }
    }
}

extension HeroCarouselView: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: HeroSlideCell.reuseID,
            for: indexPath
        ) as! HeroSlideCell
        let entry = entries[indexPath.item]
        cell.configure(entry: entry, onPlay: { [weak self] in self?.onPlay?(entry) },
                        onMore: { [weak self] in self?.onMore?(entry) })
        return cell
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let width = scrollView.bounds.width
        guard width > 0 else { return }
        let index = Int((scrollView.contentOffset.x / width).rounded())
        updateDots(index: max(0, min(index, dotViews.count - 1)))
    }
}

/// Hero 轮播的 cell。
final class HeroSlideCell: UICollectionViewCell {
    static let reuseID = "HeroSlideCell"
    private var slide: HeroSlideView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(entry: MobileHomeEntry, onPlay: @escaping () -> Void, onMore: @escaping () -> Void) {
        slide?.removeFromSuperview()
        let view = HeroSlideView(entry: entry, onPlay: onPlay, onMore: onMore)
        contentView.addFilling(view)
        slide = view
    }
}

// MARK: - 货架容器（横向 collection view）

/// 横向货架：卡宽 150、间距 12、左右边距 20、不吸附、惯性滑动。
final class ShelfCollectionView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private(set) var collectionView: UICollectionView!
    private var entries: [MobileHomeEntry] = []
    private var style: ShelfStyle = .standard
    private var showsLoginPrompt = false

    var onSelect: ((MobileHomeEntry) -> Void)?
    var onLogin: (() -> Void)?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        collectionView = UICollectionView(
            frame: .zero,
            collectionViewLayout: ShelfCollectionView.makeLayout(itemHeight: ShelfStyle.standard.cardHeight)
        )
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

    override func didMoveToWindow() {
        super.didMoveToWindow()
        collectionView.yieldHorizontalGestureToInnerScroll()
    }

    /// 货架用 flow layout：卡宽 150、间距 12、左右边距 20，横向滚动，两端不吸附。
    static func makeLayout(itemHeight: CGFloat) -> UICollectionViewFlowLayout {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: AppleUI.Metric.shelfCardW, height: itemHeight)
        layout.minimumLineSpacing = AppleUI.Metric.cardSpacing
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = UIEdgeInsets(
            top: 0,
            left: AppleUI.Metric.pageMargin,
            bottom: 0,
            right: AppleUI.Metric.pageMargin
        )
        return layout
    }

    /// 设置货架内容：`showsLoginPrompt` 为真时只显示登录引导卡。
    func configure(entries: [MobileHomeEntry], style: ShelfStyle, showsLoginPrompt: Bool) {
        self.entries = entries
        self.style = style
        self.showsLoginPrompt = showsLoginPrompt
        collectionView.setCollectionViewLayout(
            ShelfCollectionView.makeLayout(itemHeight: style.cardHeight),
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

/// 承载横向货架的 cell（首页分区用）。
final class ShelfCollectionCell: UICollectionViewCell {
    static let reuseID = "ShelfCollectionCell"
    let shelf = ShelfCollectionView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addFilling(shelf)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 分区标题行的 cell（首页分区用）。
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

/// 承载 hero 轮播的 cell。
final class HeroCarouselCell: UICollectionViewCell {
    static let reuseID = "HeroCarouselCell"
    let carousel = HeroCarouselView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addFilling(carousel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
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
