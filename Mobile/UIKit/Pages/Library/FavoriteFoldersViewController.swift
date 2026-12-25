import UIKit

// MARK: - 规格常量（设计规格 §17）

/// 收藏夹网格的尺寸常量（§17.1 / §17.2 / §17.5）：
/// 卡宽 175、卡高 132、列距 12、行距 20、左右边距 20；
/// 叠层向上再露 16（文件夹 tab 16 + 底层封面露头 16）。
enum FavoriteFoldersMetrics {
    /// 卡主体宽 175（402pt 屏：20×2 + 175×2 + 12 = 402）。
    static let cardWidth: CGFloat = 175
    /// 卡主体高 132（约 4:3）。
    static let cardHeight: CGFloat = 132
    /// 列间距 12。
    static let columnSpacing: CGFloat = 12
    /// 行间距 20（按卡主体底边算）。
    static let rowSpacing: CGFloat = 20
    /// 左右边距 20。
    static let pageMargin: CGFloat = 20

    /// 文件夹 tab：宽 52、高 16、顶角圆角 12、左边贴卡左边。
    static let tabWidth: CGFloat = 52
    static let tabHeight: CGFloat = 16
    static let tabTopRadius: CGFloat = 12
    /// 卡主体圆角 24（continuous）。
    static let bodyRadius: CGFloat = 24

    /// 底层封面：左右各内缩 14、圆角 18、压暗 12%、向上露 16。
    static let bottomCoverInset: CGFloat = 14
    static let bottomCoverRadius: CGFloat = 18
    static let bottomCoverExposure: CGFloat = 16
    static let bottomCoverDim: CGFloat = 0.12

    /// 中间层封面：左右各内缩 7、圆角 20、压暗 6%、向上露 10。
    static let middleCoverInset: CGFloat = 7
    static let middleCoverRadius: CGFloat = 20
    static let middleCoverExposure: CGFloat = 10
    static let middleCoverDim: CGFloat = 0.06

    /// 一行卡片的视觉总高：主体 132 + tab 16。
    static var visualHeight: CGFloat { cardHeight + tabHeight }

    /// 卡片形状路径：主体（圆角 24）+ 左上文件夹 tab（顶角圆角 12）合成一条路径。
    /// §17.5.2：主体与 tab 合成同一个形状，毛玻璃只用一个 blur。
    static func shapePath(width: CGFloat = cardWidth, height: CGFloat = visualHeight) -> UIBezierPath {
        let path = UIBezierPath()
        // tab：左边 → 顶左圆角 → 顶边 → 顶右圆角 → 右边
        path.move(to: CGPoint(x: 0, y: tabTopRadius))
        path.addQuadCurve(
            to: CGPoint(x: tabTopRadius, y: 0),
            controlPoint: CGPoint(x: 0, y: 0)
        )
        path.addLine(to: CGPoint(x: tabWidth - tabTopRadius, y: 0))
        path.addQuadCurve(
            to: CGPoint(x: tabWidth, y: tabTopRadius),
            controlPoint: CGPoint(x: tabWidth, y: 0)
        )
        path.addLine(to: CGPoint(x: tabWidth, y: tabHeight))
        // 主体：顶边 → 右上圆角 → 右边 → 右下圆角 → 底边 → 左下圆角 → 左边
        path.addLine(to: CGPoint(x: width - bodyRadius, y: tabHeight))
        path.addQuadCurve(
            to: CGPoint(x: width, y: tabHeight + bodyRadius),
            controlPoint: CGPoint(x: width, y: tabHeight)
        )
        path.addLine(to: CGPoint(x: width, y: height - bodyRadius))
        path.addQuadCurve(
            to: CGPoint(x: width - bodyRadius, y: height),
            controlPoint: CGPoint(x: width, y: height)
        )
        path.addLine(to: CGPoint(x: bodyRadius, y: height))
        path.addQuadCurve(
            to: CGPoint(x: 0, y: height - bodyRadius),
            controlPoint: CGPoint(x: 0, y: height)
        )
        path.addLine(to: CGPoint(x: 0, y: tabTopRadius))
        path.close()
        return path
    }

    /// 形状遮罩：主体 + tab 合成同一个形状（毛玻璃与次级面共用）。
    static func makeShapeMask() -> CAShapeLayer {
        let mask = CAShapeLayer()
        mask.path = shapePath().cgPath
        return mask
    }
}

// MARK: - 收藏夹卡片（§17.2）

/// 收藏夹卡片：从下往上三层（tab 属于前层）。
/// 1. 底层封面：第 3 条视频封面，向上露 16、内缩 14、圆角 18、压暗 12%。
/// 2. 中间层封面：第 2 条视频封面，向上露 10、内缩 7、圆角 20、压暗 6%。
/// 3. 前层毛玻璃：主体 175×132 圆角 24 + 左上文件夹 tab，材质 `systemUltraThinMaterial`
///    叠蒙色（浅色白 62% / 深色黑 38%），投影黑 12%（浅）/ 黑 45%（深），radius 14、y 8。
/// 空收藏夹（0 个视频）不用封面：前层换成不透明次级面 + 中央 `folder` 图标 28，
/// 投影减淡（黑 8% / 黑 25%），tab 保留。
final class FavoriteFolderCardView: UIView {

    /// 卡片的填充数据。
    struct Content {
        var title: String = ""
        var count: Int = 0
        var isPrivate: Bool = false
    }

    private let bottomCover = RemoteImageView()
    private let middleCover = RemoteImageView()
    private let shapeView = UIView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let tintView = UIView()
    private let solidView = UIView()
    private let folderIcon = UIImageView(image: UIImage(systemName: "folder"))
    private let lockView = UIImageView(image: UIImage(
        systemName: "lock.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .regular)
    ))
    private let titleLabel = UILabel(
        font: AppleUI.Semantic.sectionTitle,
        color: AppleUI.Role.textPrimary,
        lines: 1
    )
    private let countLabel = UILabel(
        font: AppleUI.Semantic.meta,
        color: AppleUI.Role.textSecondary,
        lines: 1
    )
    private let titleRow = UIStackView()
    private let textStack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = false

        // 投影：画在前层容器上，形状由前层内容（主体 + tab 的遮罩）决定，
        // 所以下面两层封面不带投影。浅色黑 12% / 深色黑 45%，空收藏夹减淡。
        shapeView.layer.shadowRadius = 14
        shapeView.layer.shadowOffset = CGSize(width: 0, height: 8)
        shapeView.layer.shadowOpacity = 1

        // 两层封面（在投影之上、前层之下）。
        bottomCover.placeholderIcon = nil
        bottomCover.layer.cornerRadius = FavoriteFoldersMetrics.bottomCoverRadius
        bottomCover.layer.cornerCurve = .continuous
        bottomCover.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bottomCover)

        middleCover.placeholderIcon = nil
        middleCover.layer.cornerRadius = FavoriteFoldersMetrics.middleCoverRadius
        middleCover.layer.cornerCurve = .continuous
        middleCover.translatesAutoresizingMaskIntoConstraints = false
        addSubview(middleCover)

        // 前层：主体 + tab 合成同一个形状（一条路径），只用一个 blur。
        shapeView.translatesAutoresizingMaskIntoConstraints = false
        shapeView.backgroundColor = .clear
        addSubview(shapeView)

        // 空收藏夹：不透明次级面（浅 #F2F2F2 / 深 #1C1C1E），tab 保留。
        solidView.translatesAutoresizingMaskIntoConstraints = false
        solidView.backgroundColor = AppleUI.Role.surface2
        solidView.layer.mask = FavoriteFoldersMetrics.makeShapeMask()
        shapeView.addSubview(solidView)

        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.layer.mask = FavoriteFoldersMetrics.makeShapeMask()
        shapeView.addSubview(blurView)

        tintView.translatesAutoresizingMaskIntoConstraints = false
        tintView.backgroundColor = Self.frontTint
        blurView.contentView.addSubview(tintView)

        // 空收藏夹：中央 `folder` 图标 28。
        folderIcon.tintColor = AppleUI.Role.textTertiary
        folderIcon.contentMode = .scaleAspectFit
        folderIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(folderIcon)

        // 卡片内容：标题（私密带锁）+ 「N 个视频」。
        lockView.tintColor = AppleUI.Role.textSecondary
        lockView.contentMode = .scaleAspectFit
        lockView.translatesAutoresizingMaskIntoConstraints = false
        lockView.setContentHuggingPriority(.required, for: .horizontal)
        lockView.setContentCompressionResistancePriority(.required, for: .horizontal)

        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 4
        titleRow.translatesAutoresizingMaskIntoConstraints = false
        titleRow.addArrangedSubview(lockView)
        titleRow.addArrangedSubview(titleLabel)

        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 4
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleRow)
        textStack.addArrangedSubview(countLabel)
        addSubview(textStack)

        NSLayoutConstraint.activate([
            lockView.widthAnchor.constraint(equalToConstant: 12),
            lockView.heightAnchor.constraint(equalToConstant: 12),
            textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            textStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            textStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            folderIcon.centerXAnchor.constraint(equalTo: centerXAnchor),
            folderIcon.bottomAnchor.constraint(equalTo: textStack.topAnchor, constant: -12),
            folderIcon.widthAnchor.constraint(equalToConstant: 28),
            folderIcon.heightAnchor.constraint(equalToConstant: 28),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 前层蒙色：浅色白 62% / 深色黑 38%（下面的封面透出成柔和色块）。
    private static let frontTint = UIColor.dynamic(
        light: UIColor.white.withAlphaComponent(0.62),
        dark: UIColor.black.withAlphaComponent(0.38)
    )
    /// 投影：浅色黑 12% / 深色黑 45%。
    private static let filledShadow = UIColor.dynamic(
        light: UIColor.black.withAlphaComponent(0.12),
        dark: UIColor.black.withAlphaComponent(0.45)
    )
    /// 空收藏夹投影减淡：浅色黑 8% / 深色黑 25%。
    private static let emptyShadow = UIColor.dynamic(
        light: UIColor.black.withAlphaComponent(0.08),
        dark: UIColor.black.withAlphaComponent(0.25)
    )

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        let height = bounds.height
        // 卡主体顶边（卡视图自身就是主体区域，叠层往上露）。
        let bodyTop = height - FavoriteFoldersMetrics.cardHeight

        // 底层封面：内缩 14、向上露 16。
        bottomCover.frame = CGRect(
            x: FavoriteFoldersMetrics.bottomCoverInset,
            y: bodyTop - FavoriteFoldersMetrics.bottomCoverExposure,
            width: width - FavoriteFoldersMetrics.bottomCoverInset * 2,
            height: FavoriteFoldersMetrics.cardHeight + FavoriteFoldersMetrics.bottomCoverExposure
        )

        // 中间层封面：内缩 7、向上露 10。
        middleCover.frame = CGRect(
            x: FavoriteFoldersMetrics.middleCoverInset,
            y: bodyTop - FavoriteFoldersMetrics.middleCoverExposure,
            width: width - FavoriteFoldersMetrics.middleCoverInset * 2,
            height: FavoriteFoldersMetrics.cardHeight + FavoriteFoldersMetrics.middleCoverExposure
        )

        shapeView.frame = CGRect(
            x: 0,
            y: bodyTop - FavoriteFoldersMetrics.tabHeight,
            width: width,
            height: FavoriteFoldersMetrics.visualHeight
        )
        solidView.frame = shapeView.bounds
        blurView.frame = shapeView.bounds
        tintView.frame = blurView.contentView.bounds
    }

    /// 填充卡片内容。`covers` 是收藏夹内前几条视频的封面（0 = 第 1 条）。
    func configure(with content: Content, covers: [URL], coverPlaceholder: UIColor? = nil) {
        titleLabel.text = content.title
        countLabel.text = "\(content.count) 个视频"
        lockView.isHidden = !content.isPrivate

        // 叠层数量跟着实际视频数走：≥3 条叠两层；2 条只叠 1 层；1 条不叠；0 条不用封面。
        let isEmpty = content.count == 0
        let middleIndex = content.count >= 2 ? 1 : nil
        let bottomIndex = content.count >= 3 ? 2 : nil

        bottomCover.isHidden = bottomIndex == nil
        middleCover.isHidden = middleIndex == nil
        bottomCover.setImage(url: bottomIndex.flatMap { covers.indices.contains($0) ? covers[$0] : nil })
        middleCover.setImage(url: middleIndex.flatMap { covers.indices.contains($0) ? covers[$0] : nil })
        setDim(bottomCover, alpha: FavoriteFoldersMetrics.bottomCoverDim)
        setDim(middleCover, alpha: FavoriteFoldersMetrics.middleCoverDim)
        if let coverPlaceholder {
            bottomCover.backgroundColor = coverPlaceholder
            middleCover.backgroundColor = coverPlaceholder
        }

        // 空收藏夹：前层换不透明次级面 + 中央 folder 图标，投影减淡。
        blurView.isHidden = isEmpty
        solidView.isHidden = !isEmpty
        folderIcon.isHidden = !isEmpty
        isEmptyFolder = isEmpty
        applyShadow()

        isAccessibilityElement = true
        accessibilityLabel = "\(content.title)，\(content.count) 个视频"
        accessibilityHint = "打开收藏夹"
        accessibilityTraits = .button
    }

    /// 压暗层（黑 12% / 6%）。
    private func setDim(_ cover: RemoteImageView, alpha: CGFloat) {
        let dim: UIView
        if let existing = cover.viewWithTag(Self.dimTag) {
            dim = existing
        } else {
            dim = UIView()
            dim.tag = Self.dimTag
            dim.translatesAutoresizingMaskIntoConstraints = false
            cover.addSubview(dim)
            NSLayoutConstraint.activate([
                dim.topAnchor.constraint(equalTo: cover.topAnchor),
                dim.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
                dim.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
                dim.bottomAnchor.constraint(equalTo: cover.bottomAnchor),
            ])
        }
        dim.backgroundColor = UIColor.black.withAlphaComponent(alpha)
    }

    private static let dimTag = 9_001

    /// 空收藏夹（投影减淡）。
    private var isEmptyFolder = false

    /// 投影颜色是动态色，切换浅/深时重取一次。
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyShadow()
        }
    }

    private func applyShadow() {
        let color = isEmptyFolder ? Self.emptyShadow : Self.filledShadow
        shapeView.layer.shadowColor = color.resolvedColor(with: traitCollection).cgColor
    }
}

// MARK: - 网格单元

/// 收藏夹卡片单元。
final class FavoriteFolderCardCell: UICollectionViewCell {
    static let reuseID = "FavoriteFolderCardCell"

    private let card = FavoriteFolderCardView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.clipsToBounds = false
        clipsToBounds = false
        contentView.addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(folder: FavFolder, covers: [URL], coverPlaceholder: UIColor? = nil) {
        var content = FavoriteFolderCardView.Content()
        content.title = folder.title
        content.count = folder.count
        content.isPrivate = folder.isPrivate
        card.configure(with: content, covers: covers, coverPlaceholder: coverPlaceholder)
    }
}

/// 骨架单元：175×132 圆角 24 灰块，静态（不做闪烁动画）。
/// 骨架色统一用 `BiliUI.skeletonFill`（浅 #D1D1D6 / 深 #3A3A3C），与播放详情页骨架同色。
final class FavoriteFolderSkeletonCell: UICollectionViewCell {
    static let reuseID = "FavoriteFolderSkeletonCell"

    override init(frame: CGRect) {
        super.init(frame: frame)
        let block = UIView()
        block.translatesAutoresizingMaskIntoConstraints = false
        block.backgroundColor = BiliUI.skeletonFill
        block.layer.cornerRadius = FavoriteFoldersMetrics.bodyRadius
        block.layer.cornerCurve = .continuous
        contentView.addSubview(block)
        NSLayoutConstraint.activate([
            block.topAnchor.constraint(equalTo: contentView.topAnchor),
            block.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            block.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            block.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 空态 / 失败态（§17.3）

/// 空态：`folder.badge.plus` 图标 44 + 「还没有收藏夹」17 半粗 + 说明 13 灰 + 「新建收藏夹」按钮。
final class FavoriteFoldersEmptyView: UIView {
    init(onCreate: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "folder.badge.plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)
        ))
        icon.tintColor = AppleUI.Role.textTertiary
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel(
            text: "还没有收藏夹",
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary,
            lines: 0,
            alignment: .center
        )
        let message = UILabel(
            text: "收藏喜欢的视频，按主题整理起来",
            font: AppleUI.Semantic.meta,
            color: AppleUI.Role.textSecondary,
            lines: 0,
            alignment: .center
        )

        let button = UIButton(type: .system)
        button.setTitle("新建收藏夹", for: .normal)
        button.setTitleColor(AppleUI.Role.onBrand, for: .normal)
        button.titleLabel?.font = AppleUI.font(size: 15, weight: .semibold)
        button.backgroundColor = AppleUI.Role.brand
        button.layer.cornerRadius = 12
        button.layer.cornerCurve = .continuous
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addAction(UIAction { _ in onCreate() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [icon, title, message, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.setCustomSpacing(16, after: message)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -30),
            icon.widthAnchor.constraint(equalToConstant: 44),
            icon.heightAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 失败态：居中「加载失败，请重试」13 灰 + 「重试」按钮（品牌粉文字），位置上移 20。
final class FavoriteFoldersFailureView: UIView {
    init(onRetry: @escaping () -> Void) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel(
            text: "加载失败，请重试",
            font: AppleUI.Semantic.meta,
            color: AppleUI.Role.textSecondary,
            lines: 0,
            alignment: .center
        )
        let retry = UIButton(type: .system)
        retry.setTitle("重试", for: .normal)
        retry.setTitleColor(AppleUI.Role.brand, for: .normal)
        retry.titleLabel?.font = AppleUI.Semantic.meta
        retry.translatesAutoresizingMaskIntoConstraints = false
        retry.addAction(UIAction { _ in onRetry() }, for: .touchUpInside)
        retry.accessibilityLabel = "重试"

        let stack = UIStackView(arrangedSubviews: [label, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -20),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -30),
            retry.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 收藏夹网格页（§17）

/// 收藏夹网格页：系统大标题「收藏夹」+ 右上「+」，网格一行两个文件夹卡片。
/// 入口：「我的」页「我的收藏」。点卡片进收藏夹视频列表，长按出系统上下文菜单。
final class MobileFavoriteFoldersViewController: UIViewController {

    private enum ContentMode: String {
        case login
        case loading
        case failed
        case empty
        case grid
    }

    private let model: AppModel
    private var collectionView: UICollectionView!
    private let refreshControl = UIRefreshControl()
    private let gateView = LibraryLoginPromptView()
    private var emptyView: FavoriteFoldersEmptyView!
    private var failureView: FavoriteFoldersFailureView!
    private lazy var addItem: UIBarButtonItem = makeAddItem()

    private var folders: [FavFolder] = []
    private var mode: ContentMode = .loading
    private var signature = "\u{0}"
    private var isLoading = false

    /// 验收用调试态（`BTB_DEBUG_STATE`）：
    /// - `loading`：强制骨架态（2 列 6 格）；
    /// - `preview`：用本地假数据渲染网格，方便没有账号的模拟器核对卡片版式（不走网络）。
    /// `empty` / `error` 复用全局的 `LandingDebug`。
    private static var isPreview: Bool { LandingDebug.forceFavoritePreview }
    private static var isSkeleton: Bool { LandingDebug.forceFavoriteSkeleton }
    private static var isLoginGate: Bool { LandingDebug.forceFavoriteLogin }

    /// 预览用的假收藏夹（只用于本地核对版式）。
    private static let previewFolders: [FavFolder] = [
        FavFolder(id: 9001, title: "默认收藏夹", coverURL: nil, count: 12),
        FavFolder(id: 9002, title: "影视剪辑", coverURL: nil, count: 3, isPrivate: true),
        FavFolder(id: 9003, title: "学习资料", coverURL: nil, count: 2),
        FavFolder(id: 9004, title: "空收藏夹", coverURL: nil, count: 0),
    ]

    /// 预览用的封面占位色（没有账号时也能看清叠层关系）。
    private static let previewColors: [UIColor] = [
        UIColor(hex: 0xFB7299),
        UIColor(hex: 0x3EA6FF),
        UIColor(hex: 0xFF8A3D),
        UIColor(hex: 0x34C759),
        UIColor(hex: 0xAF52DE),
        UIColor(hex: 0x00B5C4),
    ]

    init() {
        model = MobileUIShell.shared.model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background
        navigationItem.title = "收藏夹"
        navigationItem.largeTitleDisplayMode = .always

        buildCollection()
        buildStates()
        armModel()
        applyState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if navigationController?.navigationBar.prefersLargeTitles == false {
            navigationController?.navigationBar.prefersLargeTitles = true
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        reload(force: false)
    }

    // MARK: 构建

    private func buildCollection() {
        let layout = UICollectionViewCompositionalLayout { _, _ in
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(FavoriteFoldersMetrics.cardWidth),
                heightDimension: .absolute(FavoriteFoldersMetrics.cardHeight)
            ))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .absolute(
                        FavoriteFoldersMetrics.cardWidth * 2 + FavoriteFoldersMetrics.columnSpacing
                    ),
                    heightDimension: .absolute(FavoriteFoldersMetrics.cardHeight)
                ),
                subitems: [item, item]
            )
            group.interItemSpacing = .fixed(FavoriteFoldersMetrics.columnSpacing)
            let section = NSCollectionLayoutSection(group: group)
            // 行间距 20 按「主体底边」算：卡片的 tab / 封面露头向上侵入这一段留白。
            section.interGroupSpacing = FavoriteFoldersMetrics.rowSpacing
            section.contentInsets = NSDirectionalEdgeInsets(
                top: FavoriteFoldersMetrics.tabHeight,
                leading: FavoriteFoldersMetrics.pageMargin,
                bottom: AppleUI.Metric.Grid.xl,
                trailing: FavoriteFoldersMetrics.pageMargin
            )
            return section
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = AppleUI.Role.background
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .automatic
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            FavoriteFolderCardCell.self,
            forCellWithReuseIdentifier: FavoriteFolderCardCell.reuseID
        )
        collectionView.register(
            FavoriteFolderSkeletonCell.self,
            forCellWithReuseIdentifier: FavoriteFolderSkeletonCell.reuseID
        )
        refreshControl.tintColor = AppleUI.Role.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func buildStates() {
        emptyView = FavoriteFoldersEmptyView { [weak self] in
            self?.presentEditor(for: nil)
        }
        failureView = FavoriteFoldersFailureView { [weak self] in
            self?.reload(force: true)
        }

        gateView.translatesAutoresizingMaskIntoConstraints = false
        gateView.configure(title: "登录后查看收藏", message: LoginCopy.syncFavoritesAndHistory) { [weak self] in
            self?.model.presentLogin()
        }
        view.addSubview(gateView)
        view.addSubview(emptyView)
        view.addSubview(failureView)

        NSLayoutConstraint.activate([
            gateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            gateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            gateView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            gateView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyView.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            emptyView.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),

            failureView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            failureView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            failureView.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            failureView.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),
        ])
    }

    private func makeAddItem() -> UIBarButtonItem {
        let button = UIButton(type: .system)
        button.setImage(
            UIImage(
                systemName: "plus",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            ),
            for: .normal
        )
        button.tintColor = AppleUI.Role.brand
        button.frame = CGRect(x: 0, y: 0, width: AppleUI.Metric.hitArea, height: AppleUI.Metric.hitArea)
        button.accessibilityLabel = "新建收藏夹"
        button.addTarget(self, action: #selector(addTapped), for: .touchUpInside)
        return UIBarButtonItem(customView: button)
    }

    // MARK: 数据

    private func reload(force: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            isLoading = true
            applyState()
            await self.loadFolders(force: force)
            isLoading = false
            applyState()
            self.refreshControl.endRefreshing()
        }
    }

    private func loadFolders(force: Bool) async {
        guard model.hasAccount, !Self.isPreview else { return }
        await model.loadPlaylists(force: force)
        // 卡片的叠层封面来自收藏夹内前几条视频的封面，取到后缓存。
        await model.loadFavoriteFolderPreviews(limit: 3)
    }

    @objc private func handleRefresh() {
        reload(force: true)
    }

    @objc private func addTapped() {
        presentEditor(for: nil)
    }

    private func presentEditor(for folder: FavFolder?) {
        FolderEditorViewController.present(folder: folder, from: self)
    }

    // MARK: 状态

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.hasAccount
            _ = self.model.favoriteFolders
            _ = self.model.favoriteFolderPreviews
            _ = self.model.isLoadingPlaylists
            _ = self.model.playlistsError
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyState()
        })
    }

    private func computeMode() -> ContentMode {
        if Self.isPreview { return .grid }
        if LandingDebug.forceError { return .failed }
        if LandingDebug.forceEmpty { return .empty }
        if Self.isSkeleton { return .loading }
        if Self.isLoginGate { return .login }
        guard model.hasAccount else { return .login }
        if isLoading { return .loading }
        if model.isLoadingPlaylists && model.favoriteFolders.isEmpty { return .loading }
        if model.playlistsError != nil && model.favoriteFolders.isEmpty { return .failed }
        if model.favoriteFolders.isEmpty { return .empty }
        return .grid
    }

    /// 当前要渲染的收藏夹（预览态用本地假数据）。
    private var displayedFolders: [FavFolder] {
        Self.isPreview ? Self.previewFolders : model.favoriteFolders
    }

    private func applyState() {
        let newMode = computeMode()
        let newSignature = currentSignature(mode: newMode)
        guard newSignature != signature else { return }
        signature = newSignature
        mode = newMode
        folders = displayedFolders

        gateView.isHidden = mode != .login
        emptyView.isHidden = mode != .empty
        failureView.isHidden = mode != .failed
        // 网格始终留在层级里（大标题靠它撑开），空态 / 失败态盖在上面。
        collectionView.isHidden = mode == .login
        navigationItem.rightBarButtonItem = mode == .login ? nil : addItem
        if mode == .grid || mode == .loading {
            collectionView.reloadData()
        }
        if mode == .grid {
            loadMissingPreviews()
        }
    }
    /// 新建 / 删除收藏夹后补一次叠层封面。
    private func loadMissingPreviews() {
        guard !Self.isPreview else { return }
        let missing = model.favoriteFolders.contains { folder in
            folder.count >= 2 && model.favoriteFolderPreviews[folder.id] == nil
        }
        guard missing else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadFavoriteFolderPreviews(limit: 3)
            self.applyState()
        }
    }

    private func currentSignature(mode: ContentMode) -> String {
        let folderPart = displayedFolders
            .map { "\($0.id)#\($0.title)#\($0.count)#\($0.isPrivate)" }
            .joined(separator: "|")
        let previewPart = model.favoriteFolderPreviews
            .map { "\($0.key):\($0.value.count)" }
            .sorted()
            .joined(separator: "|")
        return "\(mode.rawValue)|\(folderPart)|\(previewPart)|\(model.playlistsError ?? "")"
    }

    // MARK: 菜单

    private func folderMenu(for folder: FavFolder) -> UIMenu {
        var children: [UIMenuElement] = [
            UIAction(title: "重命名收藏夹") { [weak self] _ in
                self?.presentEditor(for: folder)
            },
        ]
        if !folder.isDefault {
            children.append(UIAction(title: "删除收藏夹", attributes: .destructive) { [weak self] _ in
                self?.confirmDelete(folder)
            })
        }
        return UIMenu(children: children)
    }

    private func confirmDelete(_ folder: FavFolder) {
        let alert = UIAlertController(
            title: "删除这个收藏夹？",
            message: "「\(folder.title)」及其中的收藏会被删除，此操作无法撤销。",
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            Task {
                do {
                    try await self.model.deleteFavoriteFolder(folder)
                } catch {
                    self.model.showToast("删除失败：\(error.localizedDescription)")
                }
            }
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }
}

// MARK: - UICollectionView 数据源

extension MobileFavoriteFoldersViewController: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        mode == .loading ? 6 : folders.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        if mode == .loading {
            return collectionView.dequeueReusableCell(
                withReuseIdentifier: FavoriteFolderSkeletonCell.reuseID,
                for: indexPath
            )
        }
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: FavoriteFolderCardCell.reuseID,
            for: indexPath
        ) as? FavoriteFolderCardCell
        if let cell, folders.indices.contains(indexPath.item) {
            let folder = folders[indexPath.item]
            if Self.isPreview {
                // 预览态：用本地占位色代替真实封面。
                let color = Self.previewColors[indexPath.item % Self.previewColors.count]
                cell.configure(
                    folder: folder,
                    covers: [],
                    coverPlaceholder: color
                )
            } else {
                cell.configure(folder: folder, covers: model.favoriteFolderPreviews[folder.id] ?? [])
            }
        }
        return cell ?? UICollectionViewCell()
    }
}

// MARK: - UICollectionView 代理

extension MobileFavoriteFoldersViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard mode == .grid, folders.indices.contains(indexPath.item) else { return }
        let folder = folders[indexPath.item]
        navigationController?.pushViewController(MobileFolderViewController(folder: folder), animated: true)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard mode == .grid, folders.indices.contains(indexPath.item) else { return nil }
        let folder = folders[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            self?.folderMenu(for: folder) ?? UIMenu()
        }
    }
}
