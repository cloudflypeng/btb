import UIKit

/// 我的关注（MobileFollowingView 的 UIKit 版）：原生导航栏 inline 标题「我的关注」，
/// 导航栏抽屉搜索条（提示「搜索我关注的 UP 主」）、关注分组胶囊栏、UP 行列表与无限滚动；未登录显示登录引导。
final class MobileFollowingViewController: LibraryListPageController, UISearchBarDelegate {

    private let searchController = UISearchController(searchResultsController: nil)

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var requiresAccount: Bool { true }
    override var loginTitle: String { "登录后查看关注" }
    override var loginMessage: String { LoginCopy.followUP }
    override var pageTitle: String { "我的关注" }
    override var horizontalInset: CGFloat { 12 }
    override var stackSpacing: CGFloat { 6 }

    override func viewDidLoad() {
        super.viewDidLoad()
        definesPresentationContext = true
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "搜索我关注的 UP 主"
        searchController.searchBar.delegate = self
        searchController.searchBar.autocapitalizationType = .none

        Task { [weak self] in
            guard let self else { return }
            await self.model.loadFollowTags()
            await self.model.loadFollowing()
        }
    }

    override func refreshPage() async {
        await model.loadFollowTags(force: true)
        await model.loadFollowing(force: true)
    }

    override func currentSignature() -> String {
        let tags = model.followTags.map { "\($0.tagid)#\($0.name)" }.joined(separator: ",")
        let ups = model.followingUPs.map {
            "\($0.mid)#\($0.name)#\($0.sign)#\($0.officialDesc)#\($0.isSpecial ? 1 : 0)#\($0.isMutual ? 1 : 0)#\($0.avatarURL?.absoluteString ?? "")"
        }.joined(separator: "|")
        return [
            tags,
            model.followTagsError ?? "",
            model.followingError ?? "",
            model.isLoadingFollowing ? "1" : "0",
            ups,
            model.followSearchKeyword,
            model.selectedFollowTagID.map(String.init) ?? "nil",
            model.followingPager.isLoadingMore ? "1" : "0",
            model.followingPager.hasMore ? "1" : "0",
            model.followingPager.failed ? "1" : "0",
        ].joined(separator: "|")
    }

    override func navigationSignature() -> String {
        "\(model.hasAccount ? 1 : 0)|\(model.followSearchInput)"
    }

    override func updateNavigationItems() {
        guard model.hasAccount else {
            navigationItem.searchController = nil
            return
        }
        navigationItem.hidesSearchBarWhenScrolling = false
        if navigationItem.searchController !== searchController {
            navigationItem.searchController = searchController
        }
        if searchController.searchBar.text != model.followSearchInput {
            searchController.searchBar.text = model.followSearchInput
        }
    }

    // MARK: - 搜索

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        model.followSearchInput = searchText
        if searchText.isEmpty, !model.followSearchKeyword.isEmpty {
            Task { await model.clearFollowingSearch() }
        }
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        Task { await model.searchFollowing() }
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        model.followSearchInput = ""
        if !model.followSearchKeyword.isEmpty {
            Task { await model.clearFollowingSearch() }
        }
    }

    // MARK: - 空态文案

    private var emptyTitle: String {
        if !model.followSearchKeyword.isEmpty { return "没有找到相关 UP 主" }
        if model.selectedFollowTagID != nil { return "该分组暂无关注" }
        return "还没有关注任何人"
    }

    private var emptyMessage: String {
        if !model.followSearchKeyword.isEmpty { return "换个关键词试试" }
        return "去发现页看看感兴趣的内容"
    }

    // MARK: - 内容

    override func buildContent() -> [UIView] {
        var views: [UIView] = []

        if let error = model.followTagsError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadFollowTags(force: true) }
            })
        }

        if !model.followTags.isEmpty {
            views.append(makeTagBar())
        }

        if let error = model.followingError {
            views.append(ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadFollowing(force: true) }
            })
        }

        if model.isLoadingFollowing && model.followingUPs.isEmpty {
            views.append(LibraryLoadingView(tint: AppThemeUI.brand))
        } else if model.followingUPs.isEmpty {
            if model.followingError == nil {
                views.append(EmptyStateView(
                    icon: "person.2",
                    title: emptyTitle,
                    message: emptyMessage,
                    iconSize: 32,
                    verticalPadding: 80
                ))
            }
        } else {
            for up in model.followingUPs {
                let row = LibraryFollowingRowView(up: up) { [weak self] in
                    guard let self else { return }
                    let route = MobileUPRoute(mid: up.mid, name: up.name, avatarURL: up.avatarURL)
                    let next = MobileUpSpaceViewController(route: route)
                    self.navigationController?.pushViewController(next, animated: true)
                }
                views.append(row)
            }
            let footer = InfiniteFooterView { [weak self] in
                Task { await self?.model.loadMoreFollowing() }
            }
            footer.update(
                isLoading: model.isLoadingFollowing || model.followingPager.isLoadingMore,
                hasMore: model.followingPager.hasMore,
                failed: model.followingPager.failed
            )
            views.append(footer)
        }
        return views
    }

    private func makeTagBar() -> UIView {
        let host = UIView()
        host.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        host.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        let searchActive = !model.followSearchKeyword.isEmpty
        let all = BiliPillControl(
            title: "全部",
            isSelected: !searchActive && model.selectedFollowTagID == nil
        ) { [weak self] in
            guard let self else { return }
            Task { await self.model.selectFollowTag(nil) }
        }
        stack.addArrangedSubview(all)

        for tag in model.followTags {
            let pill = BiliPillControl(
                title: tag.isSpecial ? "特别关注" : tag.name,
                isSelected: !searchActive && model.selectedFollowTagID == tag.tagid
            ) { [weak self] in
                guard let self else { return }
                Task { await self.model.selectFollowTag(tag.tagid) }
            }
            stack.addArrangedSubview(pill)
        }

        NSLayoutConstraint.activate([
            host.heightAnchor.constraint(equalToConstant: 38),
            scroll.topAnchor.constraint(equalTo: host.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -2),

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -2),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor, constant: -4),
        ])
        return host
    }
}
