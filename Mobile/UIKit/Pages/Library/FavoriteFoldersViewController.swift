import UIKit
import CoreImage

private enum FolderShape {
    static func path(_ size: CGSize, front: Bool) -> CGPath {
        let p = UIBezierPath()
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x:x,y:y)) }
        func quad(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) {
            p.addQuadCurve(to: CGPoint(x:x,y:y), controlPoint: CGPoint(x:a,y:b))
        }
        p.move(to: .init(x:0,y:125))
        if front {
            line(0,47); quad(12,35,0,35); line(57,35)
            p.addCurve(to: .init(x:69,y:40), controlPoint1: .init(x:63,y:35), controlPoint2: .init(x:65,y:36))
            line(79,49); quad(89,53,83,53); line(162,53); quad(174,65,174,53)
        } else {
            line(0,30); quad(12,18,0,18); line(86,18)
            p.addCurve(to: .init(x:101,y:12), controlPoint1: .init(x:94,y:18), controlPoint2: .init(x:96,y:16))
            line(110,4); quad(121,0,115,0); line(162,0); quad(174,12,174,0)
        }
        line(174,125); quad(162,137,174,137); line(12,137); quad(0,125,0,137); p.close()
        p.apply(.init(scaleX: size.width/174, y: size.height/137))
        return p.cgPath
    }
}

private actor FolderBlur {
    static let shared = FolderBlur()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let cache = NSCache<NSURL, CGImage>()
    init() { cache.totalCostLimit = 16 * 1024 * 1024 }
    func render(_ image: CGImage, url: URL) -> CGImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard !Task.isCancelled else { return nil }
        let source = CIImage(cgImage: image)
        let radius = min(source.extent.width/174, source.extent.height/137) * 10
        let output = source.clampedToExtent().applyingGaussianBlur(sigma: radius)
            .applyingFilter("CIColorControls",parameters:[kCIInputSaturationKey:1.16]).cropped(to:source.extent)
        guard let result = context.createCGImage(output,from:source.extent) else { return nil }
        cache.setObject(result,forKey:url as NSURL,cost:result.bytesPerRow * result.height)
        return result
    }
}

final class FavoriteFolderCardCell: UICollectionViewCell {
    static let reuseID = "FavoriteFolderCardCell"
    private let rear = CALayer(), glass = CALayer(), border = CAShapeLayer()
    private let rearMask = CAShapeLayer(), glassMask = CAShapeLayer()
    private let tint = CAGradientLayer()
    private let title = UILabel(), count = UILabel(), lock = UIImageView()
    private var url: URL?
    private var loading: Task<Void,Never>?
    private static func font(_ traits: UITraitCollection, title: Bool) -> UIFont {
        UIFontMetrics(forTextStyle: title ? .subheadline : .caption1).scaledFont(for: .systemFont(ofSize:title ? 15 : 12,weight:title ? .semibold : .regular),compatibleWith:traits)
    }
    static func height(for width: CGFloat, traits: UITraitCollection) -> CGFloat {
        let textHeight = ceil(font(traits,title:true).lineHeight) + ceil(font(traits,title:false).lineHeight)
        return max(width * 137/174, textHeight + 24 + width * 53/174)
    }
    override init(frame: CGRect) {
        super.init(frame:frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = "打开收藏夹"
        contentView.layer.shadowOffset = CGSize(width:0,height:9)
        contentView.layer.shadowRadius = 7
        rear.mask = rearMask; glass.mask = glassMask
        for panel in [rear,glass] {
            panel.contentsGravity = .resizeAspectFill
            panel.masksToBounds = true
            contentView.layer.addSublayer(panel)
        }
        glass.addSublayer(tint)
        tint.locations = [0.26,0.51,0.78,1]
        border.fillColor = nil; border.lineWidth = 1
        contentView.layer.addSublayer(border)
        lock.image = UIImage(systemName:"lock.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:11))
        lock.contentMode = .scaleAspectFit
        for label in [title,count] { label.lineBreakMode = .byTruncatingTail; contentView.addSubview(label) }
        contentView.addSubview(lock)
        NotificationCenter.default.addObserver(self, selector:#selector(updateAppearance), name:UIAccessibility.reduceTransparencyStatusDidChangeNotification, object:nil)
        updateAppearance()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous); updateAppearance()
    }
    @objc private func updateAppearance() {
        let dark = traitCollection.userInterfaceStyle == .dark
        let color = UIColor(hex:dark ? 0x0D0D10 : 0xFFFFFF)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        rear.backgroundColor = UIColor(hex:dark ? 0x555962 : 0xD8DCE4).cgColor
        glass.backgroundColor = rear.backgroundColor
        tint.colors = [dark ? CGFloat(0.29) : 0.17,0.46,0.91,1].map { color.withAlphaComponent(UIAccessibility.isReduceTransparencyEnabled ? 1 : $0).cgColor }
        border.strokeColor = UIColor.white.withAlphaComponent(dark ? 0.29 : 0.73).cgColor
        contentView.layer.shadowOpacity = dark ? 0.55 : 0.18
        CATransaction.commit()
        title.textColor = dark ? .white : UIColor(hex:0x141415)
        lock.tintColor = title.textColor
        count.textColor = UIColor(hex:dark ? 0xC3C3C9 : 0x595960)
        title.font = Self.font(traitCollection,title:true); count.font = Self.font(traitCollection,title:false)
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for panel in [rear,glass,tint,border,rearMask,glassMask] { panel.frame = bounds }
        rearMask.path = FolderShape.path(bounds.size,front:false)
        contentView.layer.shadowPath = rearMask.path
        glassMask.path = FolderShape.path(bounds.size,front:true); border.path = glassMask.path
        CATransaction.commit()
        let h = max(16,ceil(count.font.lineHeight)), t = max(20,ceil(title.font.lineHeight))
        count.frame = CGRect(x:14,y:bounds.height-12-h,width:bounds.width-28,height:h)
        let x: CGFloat = lock.isHidden ? 14 : 29
        title.frame = CGRect(x:x,y:count.frame.minY-t-2,width:bounds.width-x-14,height:t)
        lock.frame = CGRect(x:14,y:title.frame.midY-7,width:11,height:14)
    }
    func configure(folder: FavFolder, covers: [URL]) {
        title.text = folder.title; count.text = "\(folder.count) 个视频"; lock.isHidden = !folder.isPrivate
        accessibilityLabel = [folder.title,folder.isPrivate ? "私密" : nil,count.text].compactMap{$0}.joined(separator:"，")
        setNeedsLayout()
        let next = folder.count > 0 ? (folder.coverURL ?? covers.first) : nil
        guard url != next else { return }
        loading?.cancel(); url = next
        CATransaction.begin(); CATransaction.setDisableActions(true)
        rear.contents = nil; glass.contents = nil
        CATransaction.commit()
        guard let next else { return }
        loading = Task { [weak self] in
            guard let raw = await BtbImageCache.shared.load(next,pixels:640)?.cgImage, !Task.isCancelled,
                  let blurred = await FolderBlur.shared.render(raw,url:next), !Task.isCancelled,
                  let self, self.url == next else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            self.rear.contents = raw; self.glass.contents = blurred
            CATransaction.commit()
        }
    }
}

final class FavoriteFolderSkeletonCell: UICollectionViewCell {
    static let reuseID = "FavoriteFolderSkeletonCell"
    private let shape = CAShapeLayer()
    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.backgroundColor = BiliUI.skeletonFill
        shape.path = FolderShape.path(bounds.size,front:false)
        contentView.layer.mask = shape
    }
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

private final class FolderPaper: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError() }
    override func traitCollectionDidChange(_ old: UITraitCollection?) {
        super.traitCollectionDidChange(old)
        if traitCollection.hasDifferentColorAppearance(comparedTo: old) { setNeedsDisplay() }
    }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let dark = traitCollection.userInterfaceStyle == .dark
        for y in stride(from: CGFloat(6), to: bounds.height, by: 12) {
            let fade = min(1, max(0, (y - 145) / 54))
            ctx.setFillColor(UIColor(white: dark ? 1 : 0, alpha: (dark ? 0.05 : 0.04) * fade).cgColor)
            for x in stride(from: CGFloat(6), to: bounds.width, by: 12) {
                ctx.fillEllipse(in: CGRect(x: x-1, y: y-1, width: 2, height: 2))
            }
        }
    }
}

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
        FavFolder(id: 9002, title: "影视剪辑与电影制作幕后花絮合集", coverURL: nil, count: 3, isPrivate: true),
        FavFolder(id: 9003, title: "学习资料", coverURL: nil, count: 1),
        FavFolder(id: 9004, title: "空收藏夹", coverURL: nil, count: 0),
    ]

    init() {
        model = MobileUIShell.shared.model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? 0x101012 : 0xFAFAFA) }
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
        let layout = UICollectionViewCompositionalLayout { _, env in
            let traits = env.traitCollection
            let columns = traits.preferredContentSizeCategory.isAccessibilityCategory ? 1 : 2
            let available = max(1, env.container.effectiveContentSize.width - 40)
            let width = (available - CGFloat(columns - 1) * 14) / CGFloat(columns)
            let height = FavoriteFolderCardCell.height(for: width, traits: traits)
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .absolute(width), heightDimension: .absolute(height)))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .absolute(available), heightDimension: .absolute(height)),
                repeatingSubitem: item, count: columns)
            group.interItemSpacing = .fixed(14)
            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 28
            section.contentInsets = .init(top: 18, leading: 20, bottom: 32, trailing: 20)
            return section
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.backgroundView = FolderPaper()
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
        button.tintColor = UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? 0xFF6583 : 0xD9002B) }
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
        if isLoading && model.favoriteFolders.isEmpty { return .loading }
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
        guard newSignature != signature else {
            if mode == .grid { loadMissingPreviews() }
            return
        }
        signature = newSignature
        let refreshCells = mode == .grid && newMode == .grid && folders.map(\.id) == displayedFolders.map(\.id)
        mode = newMode
        folders = displayedFolders

        gateView.isHidden = mode != .login
        emptyView.isHidden = mode != .empty
        failureView.isHidden = mode != .failed
        // 网格始终留在层级里（大标题靠它撑开），空态 / 失败态盖在上面。
        collectionView.isHidden = mode == .login
        navigationItem.rightBarButtonItem = mode == .login ? nil : addItem
        if refreshCells && !Self.isPreview {
            for index in collectionView.indexPathsForVisibleItems where folders.indices.contains(index.item) {
                guard let cell = collectionView.cellForItem(at: index) as? FavoriteFolderCardCell else { continue }
                let folder = folders[index.item]
                cell.configure(folder: folder, covers: model.favoriteFolderPreviews[folder.id] ?? [])
            }
        } else {
            collectionView.reloadData()
        }
        if mode == .grid { loadMissingPreviews() }
    }

    private var fetchingPreviews = false
    private func loadMissingPreviews() {
        guard !Self.isPreview, !fetchingPreviews, model.hasAccount, !model.isLoadingPlaylists,
              model.favoriteFolders.contains(where: {
                  $0.count > 0 && $0.coverURL == nil && model.favoriteFolderPreviews[$0.id] == nil
              }) else { return }
        fetchingPreviews = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            await model.loadFavoriteFolderPreviews(limit: 3)
            fetchingPreviews = false
            applyState()
        }
    }

    private func currentSignature(mode: ContentMode) -> String {
        let folderPart = displayedFolders
            .map { "\($0.id)#\($0.title)#\($0.count)#\($0.isPrivate)#\($0.coverURL?.absoluteString ?? "")" }
            .joined(separator: "|")
        let previewPart = model.favoriteFolderPreviews
            .map { "\($0.key):\($0.value.first?.absoluteString ?? "")" }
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
                let covers = model.videos.compactMap(\.coverURL)
                cell.configure(folder: folder, covers: Array(covers.dropFirst(indexPath.item).prefix(1)))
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
