import UIKit

/// UP 主空间（MobileUPView 的 UIKit 版）：原生导航栏（无标题）返回；
/// 头部（头像 / 名字 / 粉丝投稿 / 签名 / 关注 + 拉黑菜单）→ 分割线 → 两列投稿网格 + 无限滚动。
final class MobileUpSpaceViewController: LibraryListPageController {

    private let route: MobileUPRoute

    /// 每位作者各存一份：连续进入别的作者再返回时，恢复本页自己的资料、投稿和分页。
    private struct Snapshot {
        var up: UPProfile?
        var videos: [VideoItem]
        var nextPage: Int
        var hasMore: Bool
    }
    private var snapshot: Snapshot?

    init(route: MobileUPRoute) {
        self.route = route
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var pageTitle: String { "" }

    private var up: UPProfile? {
        if model.activeUP?.mid == route.mid { return model.activeUP }
        return nil
    }

    /// 无横幅时,头像顶边距返回按钮底边约 24pt(返回按钮底边约 y=106,头像顶 = 130)。
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let hasBanner = up?.topPhotoURL != nil
        let base = scrollView.adjustedContentInset.top - scrollView.contentInset.top
        let target: CGFloat = hasBanner ? 0 : min(0, 114 - base)
        if abs(scrollView.contentInset.top - target) > 0.5 {
            let atTop = scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top + 1
            scrollView.contentInset.top = target
            if atTop { scrollView.contentOffset.y = -scrollView.adjustedContentInset.top }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        restoreSnapshotIfNeeded()
        super.viewWillAppear(animated)
    }

    private func restoreSnapshotIfNeeded() {
        guard model.activeUPMid != route.mid, let snapshot else { return }
        model.activeUPMid = route.mid
        model.activeUP = snapshot.up
        model.upVideos = snapshot.videos
        model.upError = nil
        model.upPager.reset()
        model.upPager.nextPage = snapshot.nextPage
        model.upPager.hasMore = snapshot.hasMore
        if snapshot.up == nil || snapshot.videos.isEmpty {
            let mid = route.mid
            Task { [weak self] in await self?.model.loadUP(mid: mid) }
        }
    }

    private func saveSnapshot() {
        guard model.activeUPMid == route.mid, !model.isLoadingUP || !model.upVideos.isEmpty else { return }
        snapshot = Snapshot(
            up: model.activeUP,
            videos: model.upVideos,
            nextPage: model.upPager.nextPage,
            hasMore: model.upPager.hasMore
        )
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let route = self.route
        Task { [weak self] in
            guard let self else { return }
            self.model.openUP(mid: route.mid, name: route.name, avatarURL: route.avatarURL)
            await self.model.loadUP(mid: route.mid)
        }
    }

    override func refreshPage() async {
        await model.loadUP(mid: route.mid)
    }

    override func currentSignature() -> String {
        saveSnapshot()
        let upKey: String
        if let up {
            upKey = [
                "\(up.mid)#\(up.name)#\(up.sign)#\(up.follower)#\(up.archiveCount)",
                up.isFollowed ? "1" : "0",
                up.isBlocked ? "1" : "0",
                up.avatarURL?.absoluteString ?? "",
            ].joined(separator: "#")
        } else {
            upKey = "nil"
        }
        return [
            "\(route.mid)#\(route.name)#\(route.avatarURL?.absoluteString ?? "")",
            upKey,
            model.isLoadingUP ? "1" : "0",
            model.upError ?? "",
            model.isUpFollowBusy ? "1" : "0",
            LibrarySignature.videos(model.upVideos),
            model.upPager.isLoadingMore ? "1" : "0",
            model.upPager.hasMore ? "1" : "0",
            model.upPager.failed ? "1" : "0",
        ].joined(separator: "|")
    }

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.upError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadUP(mid: self.route.mid) }
            })
        }

        views.append(UPHeaderView(
            route: route,
            up: up,
            isBusy: model.isUpFollowBusy,
            onFollow: { [weak self] in
                guard let self else { return }
                Task { await self.model.toggleUPFollow() }
            },
            onUnblock: { [weak self] in
                guard let self else { return }
                Task { await self.model.setUPBlocked(false) }
            },
            onRequestBlock: { [weak self] in
                self?.confirmBlock()
            }
        ))

        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = AppThemeUI.divider
        divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true
        views.append(divider)

        if model.isLoadingUP && model.upVideos.isEmpty {
            views.append(LibraryLoadingView())
        } else if model.upVideos.isEmpty {
            views.append(LibraryCenteredTextHintView(text: "还没有投稿", topPadding: 50))
        } else {
            views.append(LibraryGridBuilder.makeRows(
                videos: model.upVideos,
                presenter: self,
                onOpen: { [weak self] video in self?.openVideo(video) }
            ))
            let footer = InfiniteFooterView { [weak self] in
                Task { await self?.model.loadMoreUP() }
            }
            footer.update(
                isLoading: model.isLoadingUP || model.upPager.isLoadingMore,
                hasMore: model.upPager.hasMore,
                failed: model.upPager.failed
            )
            views.append(footer)
        }
        return views
    }

    private func confirmBlock() {
        presentConfirm(
            title: "拉黑「\(up?.name ?? route.name)」？",
            message: "拉黑后你们将无法互相关注、评论或发送消息。",
            actionTitle: "拉黑"
        ) { [weak self] in
            guard let self else { return }
            Task { await self.model.setUPBlocked(true) }
        }
    }
}
