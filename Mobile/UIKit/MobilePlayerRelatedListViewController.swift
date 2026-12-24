import UIKit

/// 「相关推荐 · 查看全部」：完整相关推荐列表（单列，卡面与首页列表同一套）。
///
/// 用系统 `UICollectionViewCompositionalLayout` + 现有的 `VideoListRowCell`，
/// 不自绘列表。
final class MobilePlayerRelatedListViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    private let videos: [VideoItem]
    private let onSelect: (VideoItem) -> Void
    private let collectionView: UICollectionView

    init(videos: [VideoItem], onSelect: @escaping (VideoItem) -> Void) {
        self.videos = videos
        self.onSelect = onSelect

        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .estimated(118)
        ))
        let group = NSCollectionLayoutGroup.vertical(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .estimated(118)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 0
        section.contentInsets = NSDirectionalEdgeInsets(
            top: 0,
            leading: AppleUI.Metric.pageMargin,
            bottom: 24,
            trailing: AppleUI.Metric.pageMargin
        )
        let layout = UICollectionViewCompositionalLayout(section: section)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background

        let title = UILabel(
            text: "相关推荐",
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary
        )
        title.translatesAutoresizingMaskIntoConstraints = false

        let close = UIButton(type: .system)
        close.translatesAutoresizingMaskIntoConstraints = false
        close.setImage(
            UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)),
            for: .normal
        )
        close.tintColor = AppleUI.Role.textTertiary
        close.accessibilityLabel = "关闭"
        close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(VideoListRowCell.self, forCellWithReuseIdentifier: VideoListRowCell.reuseID)

        view.addSubview(title)
        view.addSubview(close)
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            close.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -AppleUI.Metric.pageMargin),
            close.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),

            collectionView.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: 数据源

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        videos.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: VideoListRowCell.reuseID,
            for: indexPath
        ) as! VideoListRowCell
        cell.configure(entry: MobileHomeEntry(video: videos[indexPath.item]), showsViewCount: true)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let video = videos[indexPath.item]
        dismiss(animated: true) { [onSelect] in onSelect(video) }
    }
}
