import UIKit

/// 分区二级页（UIKit 版）：点首页「查看全部 ›」进来。
///
/// 单列 `UICollectionView` 列表：左侧封面 168 宽 16:9 圆角 12 → 右侧标题 15 Medium 最多 2 行
/// → 下方 UP 名 13 灰（热门视频分区再加播放量）。
/// 滚到底自动翻页（没有「加载更多」按钮），页脚复用 `InfiniteFooterView`。
final class MobileHomeSectionListViewController: UIViewController {

    private let section: MobileHomeSection
    private let initialEntries: [MobileHomeEntry]
    private let shell: MobileUIShell
    private var model: AppModel { shell.model }

    private let pager: MobileHomeSectionPager
    private var collectionView: UICollectionView!
    private let footer = InfiniteFooterView(
        loadingText: "正在加载更多…",
        retryText: "加载失败，请重试",
        spinnerSize: 16
    )

    private var signature = "\u{0}"
    private var didRequestFirstPage = false
    private var lastCoreState: CoreState?

    init(section: MobileHomeSection, entries: [MobileHomeEntry], shell: MobileUIShell) {
        self.section = section
        self.initialEntries = entries
        self.shell = shell
        self.pager = MobileHomeSectionPager(section: section)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background
        navigationItem.title = section.title
        navigationItem.largeTitleDisplayMode = .always

        buildCollection()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: 构建

    private func buildCollection() {
        let layout = UICollectionViewCompositionalLayout { [weak self] _, _ in
            guard let self else { return nil }
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(118)
            ))
            let group = NSCollectionLayoutGroup.vertical(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .absolute(118)
                ),
                subitems: [item]
            )
            let layoutSection = NSCollectionLayoutSection(group: group)
            layoutSection.interGroupSpacing = AppleUI.Metric.cardSpacing
            layoutSection.contentInsets = NSDirectionalEdgeInsets(
                top: 0,
                leading: AppleUI.Metric.pageMargin,
                bottom: AppleUI.Metric.contentBottomInset,
                trailing: AppleUI.Metric.pageMargin
            )
            return layoutSection
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = AppleUI.Role.background
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .automatic
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(VideoListRowCell.self, forCellWithReuseIdentifier: VideoListRowCell.reuseID)
        collectionView.register(FooterHostCell.self, forCellWithReuseIdentifier: FooterHostCell.reuseID)
        collectionView.register(LoginPromptHostCell.self, forCellWithReuseIdentifier: LoginPromptHostCell.reuseID)
        view.addSubview(collectionView)

        footer.onLoadMore = { [weak self] in
            self?.loadMore()
        }

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.hasAccount
            _ = self.model.videos
            _ = self.pager.entries
            _ = self.pager.isLoading
            _ = self.pager.hasMore
            _ = self.pager.failed
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        // 核心就绪后翻第一页。
        let coreState = model.coreState
        if coreState == .ready, lastCoreState != .ready {
            lastCoreState = coreState
            Task { [weak self] in
                guard let self else { return }
                await self.loadFirstPage()
            }
        } else {
            lastCoreState = coreState
        }

        let key = "\(section.rawValue)|\(model.hasAccount)|\(pager.entries.map(\.id).joined(separator: ","))"
        if key != signature {
            signature = key
            collectionView.reloadData()
        }
        footer.update(
            isLoading: pager.isLoading,
            hasMore: pager.hasMore,
            failed: pager.failed,
            endText: "没有更多了"
        )
    }

    // MARK: 加载

    private func loadFirstPage() async {
        guard !didRequestFirstPage else { return }
        didRequestFirstPage = true
        pager.seed(initialEntries)
        await loadMore()
    }

    private func loadMore() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.pager.loadMore(model: self.model)
            self.applyModel()
            self.triggerIfNeeded()
        }
    }

    /// 内容不足一屏时继续翻页。
    private func triggerIfNeeded() {
        guard section != .follow || model.hasAccount else { return }
        let offsetY = collectionView.contentOffset.y + collectionView.bounds.height
        if offsetY > collectionView.contentSize.height - 200 {
            footer.triggerIfNeeded()
        }
    }

    // MARK: 打开视频

    private func openVideo(_ video: VideoItem) {
        model.prefetchPlayback(video)
        shell.presentPlayer(video)
    }
}

// MARK: - 数据源

extension MobileHomeSectionListViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func numberOfSections(in collectionView: UICollectionView) -> Int { 1 }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        if self.section == .follow, !model.hasAccount { return 1 }
        return pager.entries.count + 1
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        if self.section == .follow, !model.hasAccount {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: LoginPromptHostCell.reuseID,
                for: indexPath
            ) as! LoginPromptHostCell
            cell.configure { [weak self] in
                self?.model.presentLogin()
            }
            return cell
        }
        if indexPath.item == pager.entries.count {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: FooterHostCell.reuseID,
                for: indexPath
            ) as! FooterHostCell
            cell.configure(footer: footer)
            return cell
        }
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: VideoListRowCell.reuseID,
            for: indexPath
        ) as! VideoListRowCell
        cell.configure(entry: pager.entries[indexPath.item], showsViewCount: self.section.listShowsViewCount)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if self.section == .follow, !model.hasAccount { return }
        guard indexPath.item < pager.entries.count else { return }
        openVideo(pager.entries[indexPath.item].video)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let offsetY = scrollView.contentOffset.y + scrollView.bounds.height
        if offsetY > scrollView.contentSize.height - 240 {
            footer.triggerIfNeeded()
        }
    }
}

// MARK: - 页脚 / 登录引导的承载 cell

/// 承载 `InfiniteFooterView` 的 cell。
final class FooterHostCell: UICollectionViewCell {
    static let reuseID = "FooterHostCell"

    override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(footer: InfiniteFooterView) {
        contentView.subviews.forEach { $0.removeFromSuperview() }
        contentView.addFilling(footer)
    }
}

/// 承载登录引导卡的 cell（未登录的「订阅更新」分区页）。
final class LoginPromptHostCell: UICollectionViewCell {
    static let reuseID = "LoginPromptHostCell"

    override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(onLogin: @escaping () -> Void) {
        contentView.subviews.forEach { $0.removeFromSuperview() }
        let prompt = ShelfLoginPromptCardView(onLogin: onLogin)
        contentView.addFilling(prompt)
    }
}
