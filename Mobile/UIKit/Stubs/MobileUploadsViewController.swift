import UIKit

/// 我的投稿（MobileUploadsView 的 UIKit 版）：原生导航栏返回 + inline 标题「我的投稿」，
/// 未登录显示登录引导；列表为视频行 + 无限滚动，加载失败可重试。
final class MobileUploadsViewController: LibraryListPageController {

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var requiresAccount: Bool { true }
    override var loginTitle: String { "登录后查看投稿" }
    override var loginMessage: String { LoginCopy.publish }
    override var pageTitle: String { "我的投稿" }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { [weak self] in
            guard let self, self.model.hasAccount else { return }
            await self.model.loadMyUploads()
        }
    }

    override func refreshPage() async {
        await model.loadMyUploads(force: true)
    }

    override func currentSignature() -> String {
        [
            model.isLoadingMyUploads ? "1" : "0",
            model.myUploadsError ?? "",
            LibrarySignature.videos(model.myUploads),
            model.uploadsPager.isLoadingMore ? "1" : "0",
            model.uploadsPager.hasMore ? "1" : "0",
            model.uploadsPager.failed ? "1" : "0",
        ].joined(separator: "|")
    }

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.myUploadsError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadMyUploads(force: true) }
            })
        }

        if model.isLoadingMyUploads && model.myUploads.isEmpty {
            views.append(LibraryLoadingView())
        } else if model.myUploads.isEmpty {
            views.append(LibraryEmptyHintView(icon: "video", title: "还没有投稿"))
        } else {
            for video in model.myUploads {
                let cell = LibraryVideoCell(
                    video: video,
                    menuProvider: { [weak self] in
                        LibraryVideoMenus.quickActions(video: video, presenter: self)
                    },
                    onTap: { [weak self] in self?.openVideo(video) }
                )
                views.append(cell)
            }
            let footer = InfiniteFooterView { [weak self] in
                Task { await self?.model.loadMoreMyUploads() }
            }
            footer.update(
                isLoading: model.isLoadingMyUploads || model.uploadsPager.isLoadingMore,
                hasMore: model.uploadsPager.hasMore,
                failed: model.uploadsPager.failed
            )
            views.append(footer)
        }
        return views
    }
}
