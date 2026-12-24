import UIKit

/// 收藏与播放列表（MobilePlaylistsView 的 UIKit 版）：原生导航栏 inline 标题「收藏与播放列表」，
/// 右上「+」新建收藏夹；收藏夹行可进入详情、长按编辑 / 删除；空态「还没有收藏夹」。
final class MobilePlaylistsViewController: LibraryListPageController {

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var requiresAccount: Bool { true }
    override var loginTitle: String { "登录后查看收藏" }
    override var loginMessage: String { LoginCopy.syncFavoritesAndHistory }
    override var pageTitle: String { "收藏与播放列表" }
    override var stackSpacing: CGFloat { 12 }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { [weak self] in
            guard let self, self.model.hasAccount else { return }
            await self.model.loadPlaylists()
        }
    }

    override func refreshPage() async {
        await model.loadPlaylists(force: true)
    }

    override func currentSignature() -> String {
        [
            model.isLoadingPlaylists ? "1" : "0",
            model.playlistsError ?? "",
            LibrarySignature.folders(model.favoriteFolders),
        ].joined(separator: "|")
    }

    override func navigationSignature() -> String {
        model.hasAccount ? "1" : "0"
    }

    override func updateNavigationItems() {
        guard model.hasAccount else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let image = UIImage(
            systemName: "plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        )
        let item = UIBarButtonItem(image: image, style: .plain, target: self, action: #selector(addTapped))
        item.tintColor = AppThemeUI.text
        navigationItem.rightBarButtonItem = item
    }

    @objc private func addTapped() {
        FolderEditorViewController.present(folder: nil, from: self)
    }

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.playlistsError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadPlaylists(force: true) }
            })
        }

        if model.isLoadingPlaylists && model.favoriteFolders.isEmpty {
            views.append(LibraryLoadingView())
        } else if model.favoriteFolders.isEmpty {
            if model.playlistsError == nil {
                views.append(EmptyStateView(
                    icon: "star",
                    title: "还没有收藏夹",
                    message: "收藏的视频会出现在这里。",
                    iconSize: 32,
                    verticalPadding: 80
                ))
            }
        } else {
            for folder in model.favoriteFolders {
                let row = LibraryFolderRowView(
                    folder: folder,
                    menuProvider: { [weak self] in self?.folderMenu(for: folder) },
                    onTap: { [weak self] in
                        guard let self else { return }
                        let next = MobileFolderViewController(folder: folder)
                        self.navigationController?.pushViewController(next, animated: true)
                    }
                )
                views.append(row)
            }
        }
        return views
    }

    private func folderMenu(for folder: FavFolder) -> UIMenu {
        var children: [UIMenuElement] = [
            UIAction(title: "编辑收藏夹") { [weak self] _ in
                guard let self else { return }
                FolderEditorViewController.present(folder: folder, from: self)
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
        presentConfirm(
            title: "删除这个收藏夹？",
            message: "「\(folder.title)」及其中的收藏会被删除，此操作无法撤销。",
            actionTitle: "删除"
        ) { [weak self] in
            guard let self else { return }
            Task {
                do {
                    try await self.model.deleteFavoriteFolder(folder)
                } catch {
                    self.model.showToast("删除失败：\(error.localizedDescription)")
                }
            }
        }
    }
}
