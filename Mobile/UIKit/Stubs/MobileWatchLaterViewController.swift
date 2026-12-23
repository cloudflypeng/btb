import UIKit

/// 稍后再看（MobileWatchLaterView 的 UIKit 版）：原生导航栏 inline 标题「稍后再看」，
/// 右上清空按钮（确认弹层）；每行长按移出稍后再看；无限滚动。
final class MobileWatchLaterViewController: LibraryListPageController {

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var requiresAccount: Bool { true }
    override var loginTitle: String { "登录后使用稍后再看" }
    override var loginMessage: String { "在视频上点“稍后看”即可保存到这里。" }
    override var pageTitle: String { "稍后再看" }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { [weak self] in
            guard let self, self.model.hasAccount else { return }
            await self.model.loadWatchLater()
        }
    }

    override func refreshPage() async {
        await model.loadWatchLater(force: true)
    }

    override func currentSignature() -> String {
        [
            model.isLoadingLater ? "1" : "0",
            model.laterError ?? "",
            LibrarySignature.videos(model.laterVideos),
            model.laterPager.isLoadingMore ? "1" : "0",
            model.laterPager.hasMore ? "1" : "0",
            model.laterPager.failed ? "1" : "0",
        ].joined(separator: "|")
    }

    override func navigationSignature() -> String {
        "\(model.hasAccount ? 1 : 0)|\(model.laterVideos.isEmpty ? 0 : 1)"
    }

    override func updateNavigationItems() {
        guard model.hasAccount, !model.laterVideos.isEmpty else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let image = UIImage(
            systemName: "ellipsis.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        )
        let item = UIBarButtonItem(image: image, style: .plain, target: self, action: #selector(clearTapped))
        item.tintColor = AppThemeUI.text
        navigationItem.rightBarButtonItem = item
    }

    @objc private func clearTapped() {
        presentConfirm(
            title: "清空稍后再看？",
            message: "稍后再看中的全部视频会被移除，不会影响收藏夹。",
            actionTitle: "清空"
        ) { [weak self] in
            guard let self else { return }
            Task {
                do {
                    try await self.model.clearWatchLater()
                } catch {
                    self.model.showToast("清空失败：\(error.localizedDescription)")
                }
            }
        }
    }

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.laterError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadWatchLater(force: true) }
            })
        }

        if model.isLoadingLater && model.laterVideos.isEmpty {
            views.append(LibraryLoadingView())
        } else if model.laterVideos.isEmpty {
            views.append(LibraryEmptyHintView(icon: "bookmark", title: "这里还是空的"))
        } else {
            for video in model.laterVideos {
                let cell = LibraryVideoCell(
                    video: video,
                    menuProvider: { [weak self] in self?.removeMenu(for: video) },
                    onTap: { [weak self] in self?.openVideo(video) }
                )
                views.append(cell)
            }
            let footer = InfiniteFooterView { [weak self] in
                Task { await self?.model.loadMoreWatchLater() }
            }
            footer.update(
                isLoading: model.isLoadingLater || model.laterPager.isLoadingMore,
                hasMore: model.laterPager.hasMore,
                failed: model.laterPager.failed
            )
            views.append(footer)
        }
        return views
    }

    private func removeMenu(for video: VideoItem) -> UIMenu {
        UIMenu(children: [
            UIAction(title: "移出稍后再看", attributes: .destructive) { [weak self] _ in
                guard let self else { return }
                Task {
                    do {
                        try await self.model.removeFromWatchLater(video)
                    } catch {
                        self.model.showToast("移除失败：\(error.localizedDescription)")
                    }
                }
            },
        ])
    }
}
