import UIKit

/// 收藏夹内容（MobileFolderView 的 UIKit 版）：原生导航栏 inline 标题（收藏夹名），
/// 右上「选择 / 完成」+ 菜单（编辑收藏夹 / 清空收藏夹 / 删除收藏夹）；
/// 选择模式底部操作栏（已选数量 / 移动 / 取消收藏）；移动到收藏夹选择器与编辑收藏夹表单。
final class MobileFolderViewController: LibraryListPageController {

    private let folder: FavFolder
    private var isSelecting = false
    private var selected = Set<String>()
    private var selectionBar: FolderSelectionBarView?

    init(folder: FavFolder) {
        self.folder = folder
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var currentFolder: FavFolder {
        if let selected = model.selectedFolder, selected.id == folder.id { return selected }
        return folder
    }

    private var selectedVideos: [VideoItem] {
        model.folderVideos.filter { selected.contains($0.bvid) }
    }

    override var pageTitle: String { currentFolder.title }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { [weak self] in
            guard let self else { return }
            await self.model.loadFolderVideos(self.folder)
        }
    }

    override func refreshPage() async {
        await model.loadFolderVideos(folder)
    }

    override func currentSignature() -> String {
        [
            "\(currentFolder.id)#\(currentFolder.title)#\(currentFolder.count)#\(currentFolder.isDefault)",
            isSelecting ? "1" : "0",
            selected.sorted().joined(separator: ","),
            model.isLoadingFolderVideos ? "1" : "0",
            model.folderError ?? "",
            LibrarySignature.videos(model.folderVideos),
            model.folderPager.isLoadingMore ? "1" : "0",
            model.folderPager.hasMore ? "1" : "0",
            model.folderPager.failed ? "1" : "0",
        ].joined(separator: "|")
    }

    override func navigationSignature() -> String {
        "\(isSelecting ? 1 : 0)|\(model.folderVideos.isEmpty ? 0 : 1)|\(currentFolder.isDefault ? 1 : 0)"
    }

    override func updateNavigationItems() {
        var items: [UIBarButtonItem] = []

        if !isSelecting {
            let image = UIImage(
                systemName: "ellipsis.circle",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            )
            let menuItem = UIBarButtonItem(image: image, menu: makeMenu())
            menuItem.tintColor = AppThemeUI.text
            items.append(menuItem)
        }
        if !model.folderVideos.isEmpty {
            let selectItem = UIBarButtonItem(
                title: isSelecting ? "完成" : "选择",
                style: .plain,
                target: self,
                action: #selector(toggleSelecting)
            )
            selectItem.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 13.5, weight: .medium)], for: .normal)
            selectItem.tintColor = AppThemeUI.text
            items.append(selectItem)
        }
        navigationItem.rightBarButtonItems = items.isEmpty ? nil : items
    }

    private func makeMenu() -> UIMenu {
        var children: [UIMenuElement] = [
            UIAction(title: "编辑收藏夹") { [weak self] _ in
                self?.presentEditor()
            },
            UIAction(title: "清空收藏夹", attributes: .destructive) { [weak self] _ in
                self?.confirmClear()
            },
        ]
        if !currentFolder.isDefault {
            children.append(UIAction(title: "删除收藏夹", attributes: .destructive) { [weak self] _ in
                self?.confirmDelete()
            })
        }
        return UIMenu(children: children)
    }

    override func updateBottomBar() {
        guard isSelecting else {
            setBottomBar(nil, height: 0)
            return
        }
        let bar: FolderSelectionBarView
        if let existing = selectionBar {
            bar = existing
        } else {
            let created = FolderSelectionBarView(
                onMove: { [weak self] in self?.presentMovePicker() },
                onRemove: { [weak self] in
                    guard let self else { return }
                    Task { await self.removeSelected() }
                }
            )
            selectionBar = created
            bar = created
        }
        bar.update(count: selected.count, enabled: !selected.isEmpty)
        setBottomBar(bar, height: 54)
    }

    // MARK: - 内容

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.folderError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadFolderVideos(self.folder) }
            })
        }

        if model.isLoadingFolderVideos && model.folderVideos.isEmpty {
            views.append(LibraryLoadingView())
        } else if model.folderVideos.isEmpty {
            views.append(LibraryCenteredTextHintView(text: "这个收藏夹还没有视频", topPadding: 60))
        } else {
            for video in model.folderVideos {
                if isSelecting {
                    views.append(makeSelectionRow(video))
                } else {
                    let cell = LibraryVideoCell(
                        video: video,
                        menuProvider: { [weak self] in self?.unfavoriteMenu(for: video) },
                        onTap: { [weak self] in self?.openVideo(video) }
                    )
                    views.append(cell)
                }
            }
            let footer = InfiniteFooterView { [weak self] in
                Task { await self?.model.loadMoreFolderVideos() }
            }
            footer.update(
                isLoading: model.isLoadingFolderVideos || model.folderPager.isLoadingMore,
                hasMore: model.folderPager.hasMore,
                failed: model.folderPager.failed
            )
            views.append(footer)
        }
        return views
    }

    private func makeSelectionRow(_ video: VideoItem) -> UIView {
        let isSelected = selected.contains(video.bvid)
        let row = LibraryRowControl(pressScale: nil, haptic: false, onTap: { [weak self] in
            self?.toggle(video)
        })

        let check = UIImageView(image: UIImage(
            systemName: isSelected ? "checkmark.circle.fill" : "circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        ))
        check.tintColor = isSelected ? AppThemeUI.brand : AppThemeUI.tertiary
        check.contentMode = .scaleAspectFit
        check.translatesAutoresizingMaskIntoConstraints = false
        check.setContentHuggingPriority(.required, for: .horizontal)
        check.setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            check.widthAnchor.constraint(equalToConstant: 24),
            check.heightAnchor.constraint(equalToConstant: 24),
        ])

        let content = LibraryVideoRowContent(video: video)
        content.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [check, content])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 10
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        row.addFilling(stack)
        return row
    }

    private func unfavoriteMenu(for video: VideoItem) -> UIMenu {
        UIMenu(children: [
            UIAction(title: "取消收藏", attributes: .destructive) { [weak self] _ in
                guard let self else { return }
                Task {
                    do {
                        try await self.model.removeFavoriteVideos([video], from: self.currentFolder)
                    } catch {
                        self.model.showToast("取消收藏失败：\(error.localizedDescription)")
                    }
                }
            },
        ])
    }

    // MARK: - 选择模式

    @objc private func toggleSelecting() {
        isSelecting.toggle()
        selected.removeAll()
        apply()
    }

    private func toggle(_ video: VideoItem) {
        if selected.contains(video.bvid) {
            selected.remove(video.bvid)
        } else {
            selected.insert(video.bvid)
        }
        apply()
    }

    private func removeSelected() async {
        let videos = selectedVideos
        guard !videos.isEmpty else { return }
        do {
            try await model.removeFavoriteVideos(videos, from: currentFolder)
            selected.removeAll()
            isSelecting = false
            apply()
        } catch {
            model.showToast("取消收藏失败：\(error.localizedDescription)")
        }
    }

    private func moveSelected(to target: FavFolder) async {
        let videos = selectedVideos
        guard !videos.isEmpty else { return }
        do {
            try await model.moveFavoriteVideos(videos, from: currentFolder, to: target)
            selected.removeAll()
            isSelecting = false
            apply()
        } catch {
            model.showToast("移动失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 弹层

    private func presentEditor() {
        FolderEditorViewController.present(folder: currentFolder, from: self)
    }

    private func presentMovePicker() {
        let folders = model.favoriteFolders.filter { $0.id != currentFolder.id }
        FolderPickerViewController.present(folders: folders, from: self) { [weak self] target in
            guard let self else { return }
            Task { await self.moveSelected(to: target) }
        }
    }

    private func confirmClear() {
        let name = currentFolder.title
        presentConfirm(
            title: "清空这个收藏夹？",
            message: "「\(name)」中的视频会被全部移除。",
            actionTitle: "清空"
        ) { [weak self] in
            guard let self else { return }
            Task {
                do {
                    try await self.model.cleanFavoriteFolder(self.currentFolder)
                } catch {
                    self.model.showToast("清空失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func confirmDelete() {
        presentConfirm(
            title: "删除这个收藏夹？",
            message: "收藏夹及其中的收藏会被删除，此操作无法撤销。",
            actionTitle: "删除"
        ) { [weak self] in
            guard let self else { return }
            Task {
                do {
                    try await self.model.deleteFavoriteFolder(self.currentFolder)
                    if let nav = self.navigationController, nav.viewControllers.first !== self {
                        nav.popViewController(animated: true)
                    } else {
                        self.dismiss(animated: true)
                    }
                } catch {
                    self.model.showToast("删除失败：\(error.localizedDescription)")
                }
            }
        }
    }
}
