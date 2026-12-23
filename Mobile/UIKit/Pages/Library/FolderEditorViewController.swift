import UIKit

/// 新建 / 编辑收藏夹表单（MobileFolderEditorSheet 的 UIKit 版）：
/// 以 medium / large detent 的 sheet 呈现，系统 insetGrouped 表单（名称 / 简介 / 私密开关 / 错误）。
final class FolderEditorViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextViewDelegate {

    private let folder: FavFolder?
    private var model: AppModel { MobileUIShell.shared.model }

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let nameField = UITextField()
    private let introTextView = UITextView()
    private let introPlaceholder = UILabel(text: "一句话介绍（可选）", font: .systemFont(ofSize: 17), color: .placeholderText)
    private let privateSwitch = UISwitch()
    private lazy var saveItem: UIBarButtonItem = {
        let item = UIBarButtonItem(title: "保存", style: .plain, target: self, action: #selector(saveTapped))
        item.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 14, weight: .semibold)], for: .normal)
        item.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 14, weight: .semibold)], for: .disabled)
        return item
    }()

    private var isSaving = false
    private var errorText: String?

    private enum Section {
        case name
        case intro
        case privacy
        case error
    }

    private var sections: [Section] {
        var list: [Section] = [.name, .intro, .privacy]
        if errorText != nil { list.append(.error) }
        return list
    }

    init(folder: FavFolder?) {
        self.folder = folder
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func present(folder: FavFolder?, from presenter: UIViewController) {
        let editor = FolderEditorViewController(folder: folder)
        let nav = UINavigationController(rootViewController: editor)
        nav.modalPresentationStyle = .pageSheet
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        presenter.present(nav, animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = folder == nil ? "新建收藏夹" : "编辑收藏夹"
        navigationItem.largeTitleDisplayMode = .inline
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "取消", style: .plain, target: self, action: #selector(cancelTapped))

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.keyboardDismissMode = .interactive
        tableView.estimatedRowHeight = 60
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])

        nameField.text = folder?.title ?? ""
        nameField.placeholder = "收藏夹名称"
        nameField.font = .systemFont(ofSize: 17)
        nameField.textColor = .label
        nameField.autocapitalizationType = .none
        nameField.autocorrectionType = .no
        nameField.returnKeyType = .done
        nameField.addTarget(self, action: #selector(nameChanged), for: .editingChanged)

        introTextView.text = folder?.intro ?? ""
        introTextView.font = .systemFont(ofSize: 17)
        introTextView.textColor = .label
        introTextView.backgroundColor = .clear
        introTextView.textContainerInset = .zero
        introTextView.textContainer.lineFragmentPadding = 0
        introTextView.isScrollEnabled = true
        introTextView.delegate = self
        introPlaceholder.translatesAutoresizingMaskIntoConstraints = false
        introPlaceholder.isHidden = !(introTextView.text.isEmpty)

        privateSwitch.isOn = folder?.isPrivate ?? false
        privateSwitch.onTintColor = AppThemeUI.brand

        updateSaveItem()
    }

    // MARK: - 导航栏

    private func updateSaveItem() {
        if isSaving {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        } else {
            saveItem.isEnabled = !(nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            navigationItem.rightBarButtonItem = saveItem
        }
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func nameChanged() {
        updateSaveItem()
    }

    @objc private func saveTapped() {
        guard !isSaving else { return }
        let name = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let intro = (introTextView.text ?? "").trimmingCharacters(in: .whitespaces)
        let privacy = privateSwitch.isOn ? 1 : 0
        view.endEditing(true)
        isSaving = true
        errorText = nil
        updateSaveItem()
        tableView.reloadData()

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                if let folder = self.folder {
                    try await self.model.updateFavoriteFolder(
                        folder,
                        title: name,
                        intro: intro,
                        privacy: privacy,
                        cover: folder.cover
                    )
                } else {
                    _ = try await self.model.createFavoriteFolder(
                        title: name,
                        intro: intro,
                        privacy: privacy,
                        cover: ""
                    )
                }
                self.dismiss(animated: true)
            } catch {
                self.isSaving = false
                self.errorText = error.localizedDescription
                self.updateSaveItem()
                self.tableView.reloadData()
            }
        }
    }

    // MARK: - 表格

    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch sections[section] {
        case .name: return "名称"
        case .intro: return "简介"
        case .privacy, .error: return nil
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch sections[section] {
        case .privacy: return "私密收藏夹仅自己可见。"
        default: return nil
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        switch sections[indexPath.section] {
        case .name: return 44
        case .intro: return 88
        case .privacy: return 44
        case .error: return UITableView.automaticDimension
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.selectionStyle = .none
        let section = sections[indexPath.section]
        switch section {
        case .name:
            nameField.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(nameField)
            NSLayoutConstraint.activate([
                nameField.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
                nameField.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
                nameField.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                nameField.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
            ])
        case .intro:
            introTextView.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(introTextView)
            cell.contentView.addSubview(introPlaceholder)
            NSLayoutConstraint.activate([
                introTextView.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
                introTextView.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
                introTextView.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 11),
                introTextView.heightAnchor.constraint(equalToConstant: 66),
                introPlaceholder.leadingAnchor.constraint(equalTo: introTextView.leadingAnchor),
                introPlaceholder.topAnchor.constraint(equalTo: introTextView.topAnchor),
            ])
            introPlaceholder.isHidden = !introTextView.text.isEmpty
        case .privacy:
            cell.textLabel?.text = "私密收藏夹"
            cell.textLabel?.font = .systemFont(ofSize: 17)
            cell.textLabel?.textColor = .label
            cell.accessoryView = privateSwitch
        case .error:
            let label = UILabel(
                text: errorText,
                font: .systemFont(ofSize: 12),
                color: .systemRed,
                lines: 0
            )
            label.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
                label.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
                label.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
                label.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
            ])
        }
        return cell
    }

    func textViewDidChange(_ textView: UITextView) {
        introPlaceholder.isHidden = !textView.text.isEmpty
    }
}
