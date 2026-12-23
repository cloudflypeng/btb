import UIKit

/// 历史记录（MobileHistoryView(hidesTabBar: true) 的 UIKit 版）：原生导航栏 inline 标题「历史记录」，
/// 右上菜单（暂停 / 恢复记录历史、清空历史记录）；暂停提示条；每行长按删除这条记录；无限滚动。
final class MobileHistoryViewController: LibraryListPageController {

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var requiresAccount: Bool { true }
    override var loginTitle: String { "登录后查看历史" }
    override var loginMessage: String { LoginCopy.syncFavoritesAndHistory }
    override var pageTitle: String { "历史记录" }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { [weak self] in
            guard let self, self.model.hasAccount else { return }
            await self.model.loadHistoryVideos()
            await self.model.loadHistoryStatus()
        }
    }

    override func refreshPage() async {
        await model.loadHistoryVideos(force: true)
        await model.loadHistoryStatus(force: true)
    }

    override func currentSignature() -> String {
        [
            model.historyPaused ? "1" : "0",
            model.isLoadingHistory ? "1" : "0",
            model.historyError ?? "",
            LibrarySignature.videos(model.history),
            model.historyPager.isLoadingMore ? "1" : "0",
            model.historyPager.hasMore ? "1" : "0",
            model.historyPager.failed ? "1" : "0",
        ].joined(separator: "|")
    }

    override func navigationSignature() -> String {
        "\(model.hasAccount ? 1 : 0)|\(model.history.isEmpty ? 0 : 1)|\(model.historyPaused ? 1 : 0)"
    }

    override func updateNavigationItems() {
        guard model.hasAccount, !model.history.isEmpty else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let paused = model.historyPaused
        let toggle = UIAction(
            title: paused ? "恢复记录历史" : "暂停记录历史",
            image: UIImage(systemName: paused ? "play.circle" : "pause.circle")
        ) { [weak self] _ in
            guard let self else { return }
            Task {
                do {
                    try await self.model.setHistoryPaused(!self.model.historyPaused)
                } catch {
                    self.model.showToast("设置失败：\(error.localizedDescription)")
                }
            }
        }
        let clear = UIAction(title: "清空历史记录", attributes: .destructive) { [weak self] _ in
            self?.confirmClearHistory()
        }
        let image = UIImage(
            systemName: "ellipsis.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        )
        let item = UIBarButtonItem(image: image, menu: UIMenu(children: [toggle, clear]))
        item.tintColor = AppThemeUI.text
        navigationItem.rightBarButtonItem = item
    }

    private func confirmClearHistory() {
        presentConfirm(
            title: "清空全部历史记录？",
            message: "此操作会删除账号下的全部观看记录，无法撤销。",
            actionTitle: "清空历史"
        ) { [weak self] in
            guard let self else { return }
            Task {
                do {
                    try await self.model.clearHistory()
                } catch {
                    self.model.showToast("清空失败：\(error.localizedDescription)")
                }
            }
        }
    }

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.historyError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadHistoryVideos(force: true) }
            })
        }

        if model.isLoadingHistory && model.history.isEmpty {
            views.append(LibraryLoadingView())
        } else if model.history.isEmpty {
            views.append(LibraryEmptyHintView(icon: "clock.arrow.circlepath", title: "还没有观看记录"))
        } else {
            if model.historyPaused {
                views.append(LibraryPausedBannerView())
            }
            for video in model.history {
                let cell = LibraryVideoCell(
                    video: video,
                    menuProvider: { [weak self] in self?.deleteMenu(for: video) },
                    onTap: { [weak self] in self?.openVideo(video) }
                )
                views.append(cell)
            }
            let footer = InfiniteFooterView { [weak self] in
                Task { await self?.model.loadMoreHistory() }
            }
            footer.update(
                isLoading: model.isLoadingHistory || model.historyPager.isLoadingMore,
                hasMore: model.historyPager.hasMore,
                failed: model.historyPager.failed
            )
            views.append(footer)
        }
        return views
    }

    private func deleteMenu(for video: VideoItem) -> UIMenu {
        UIMenu(children: [
            UIAction(title: "删除这条记录", attributes: .destructive) { [weak self] _ in
                guard let self else { return }
                Task {
                    do {
                        try await self.model.deleteHistoryEntry(video)
                    } catch {
                        self.model.showToast("删除失败：\(error.localizedDescription)")
                    }
                }
            },
        ])
    }
}
