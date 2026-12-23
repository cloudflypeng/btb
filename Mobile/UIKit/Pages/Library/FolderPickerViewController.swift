import UIKit

/// 移动到收藏夹选择器（MobileFolderPickerSheet 的 UIKit 版）：
/// medium / large detent sheet，系统 insetGrouped 列表，每行 56×34 封面 + 标题 + 视频数 + 私密锁。
final class FolderPickerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let folders: [FavFolder]
    private let onPick: (FavFolder) -> Void
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let cellID = "FolderPickerCell"

    init(folders: [FavFolder], onPick: @escaping (FavFolder) -> Void) {
        self.folders = folders
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func present(folders: [FavFolder], from presenter: UIViewController, onPick: @escaping (FavFolder) -> Void) {
        let picker = FolderPickerViewController(folders: folders, onPick: onPick)
        let nav = UINavigationController(rootViewController: picker)
        nav.modalPresentationStyle = .pageSheet
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        presenter.present(nav, animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "移动到收藏夹"
        navigationItem.largeTitleDisplayMode = .inline
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "取消", style: .plain, target: self, action: #selector(cancelTapped))

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 54
        tableView.register(FolderPickerCell.self, forCellReuseIdentifier: cellID)
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(folders.count, 1)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if folders.isEmpty {
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.selectionStyle = .none
            cell.textLabel?.text = "没有其他收藏夹"
            cell.textLabel?.font = .systemFont(ofSize: 17)
            cell.textLabel?.textColor = AppThemeUI.secondary
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: cellID, for: indexPath) as! FolderPickerCell
        cell.configure(folder: folders[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !folders.isEmpty else { return }
        let folder = folders[indexPath.row]
        onPick(folder)
        dismiss(animated: true)
    }
}

private final class FolderPickerCell: UITableViewCell {
    private let cover = RemoteImageView()
    private let titleLabel = UILabel(
        text: nil,
        font: .systemFont(ofSize: 14, weight: .medium),
        color: AppThemeUI.text
    )
    private let countLabel = UILabel(
        text: nil,
        font: .systemFont(ofSize: 11),
        color: AppThemeUI.secondary
    )
    private let lockView = UIImageView(image: UIImage(
        systemName: "lock.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .regular)
    ))

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        cover.clipsToBounds = true
        cover.layer.cornerRadius = 6
        cover.layer.cornerCurve = .continuous
        cover.backgroundColor = BiliUI.canvasAlt
        cover.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.lineBreakMode = .byTruncatingTail

        let textStack = UIStackView(arrangedSubviews: [titleLabel, countLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        lockView.tintColor = AppThemeUI.tertiary
        lockView.contentMode = .scaleAspectFit
        lockView.translatesAutoresizingMaskIntoConstraints = false
        lockView.setContentHuggingPriority(.required, for: .horizontal)
        lockView.setContentCompressionResistancePriority(.required, for: .horizontal)

        contentView.addSubview(cover)
        contentView.addSubview(textStack)
        contentView.addSubview(lockView)

        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 56),
            cover.heightAnchor.constraint(equalToConstant: 34),

            textStack.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 12),
            textStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: lockView.leadingAnchor, constant: -8),

            lockView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            lockView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            lockView.widthAnchor.constraint(equalToConstant: 14),
            lockView.heightAnchor.constraint(equalToConstant: 14),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(folder: FavFolder) {
        cover.setImage(url: folder.coverURL, pixels: 168)
        titleLabel.text = folder.title
        countLabel.text = "\(folder.count) 个视频"
        lockView.isHidden = !folder.isPrivate
    }
}
