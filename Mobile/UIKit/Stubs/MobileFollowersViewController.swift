import UIKit

/// 「我的粉丝」（UIKit 版，对应 `MobileFollowersView`）：未登录给登录提示，
/// 已登录给粉丝列表（总数、行、无限滚动页脚、空态 / 错误重试）。
final class MobileFollowersViewController: UIViewController {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }

    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private let promptHost = UIView()

    private var footer: InfiniteFooterView?
    private var signature = "\u{0}"
    private var requestedInitialLoad = false

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "我的粉丝"
        navigationItem.largeTitleDisplayMode = .never

        buildViews()
        armModel()
        applyModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: - 构建

    private func buildViews() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        scrollView.delegate = self
        view.addSubview(scrollView)

        refreshControl.tintColor = AppThemeUI.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 6
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        promptHost.translatesAutoresizingMaskIntoConstraints = false
        promptHost.isHidden = true
        view.addSubview(promptHost)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -24),

            promptHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            promptHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            promptHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            promptHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadFollowers(force: true)
            self.refreshControl.endRefreshing()
        }
    }

    // MARK: - 观察与渲染

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.hasAccount
            _ = self.model.activeAccount?.mid
            _ = self.model.followers
            _ = self.model.followersTotal
            _ = self.model.followersError
            _ = self.model.isLoadingFollowers
            _ = self.model.followersPager.isLoadingMore
            _ = self.model.followersPager.hasMore
            _ = self.model.followersPager.failed
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        guard model.hasAccount else {
            requestedInitialLoad = false
            signature = "loggedOut"
            scrollView.isHidden = true
            promptHost.isHidden = false
            if promptHost.subviews.isEmpty {
                let prompt = ProfileLoginPromptView(
                    title: "登录后查看粉丝",
                    message: "登录后可以看到关注你的用户。"
                ) { [weak self] in
                    self?.model.presentLogin()
                }
                promptHost.addFilling(prompt)
            }
            return
        }

        promptHost.isHidden = true
        scrollView.isHidden = false

        if !requestedInitialLoad {
            requestedInitialLoad = true
            Task { [weak self] in
                guard let self else { return }
                await self.model.loadFollowers()
            }
        }

        let rowsKey = model.followers.map {
            "\($0.mid)|\($0.name)|\($0.avatarURL?.absoluteString ?? "")|\($0.sign)|\($0.officialDesc)|\($0.isSpecial)|\($0.isMutual)"
        }.joined(separator: ",")
        let sig = [
            "\(model.activeAccount?.mid ?? 0)",
            model.followersError ?? "",
            "\(model.followersTotal)",
            "\(model.isLoadingFollowers)",
            "\(model.followersPager.isLoadingMore)",
            "\(model.followersPager.hasMore)",
            "\(model.followersPager.failed)",
            rowsKey,
        ].joined(separator: "#")
        guard sig != signature else { return }
        signature = sig

        footer = nil
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        if let error = model.followersError {
            let banner = ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadFollowers(force: true) }
            }
            contentStack.addArrangedSubview(banner)
        }

        if model.isLoadingFollowers && model.followers.isEmpty {
            contentStack.addArrangedSubview(makeLoadingView())
        } else if model.followers.isEmpty {
            let empty = EmptyStateView(
                icon: "person.2",
                title: "还没有粉丝",
                message: "多发点内容，吸引大家关注你吧",
                iconSize: 32,
                verticalPadding: 80
            )
            contentStack.addArrangedSubview(empty)
        } else {
            if model.followersTotal > 0 {
                contentStack.addArrangedSubview(makeTotalHeader())
            }
            for follower in model.followers {
                let row = ProfileFollowerRowView(follower: follower) { [weak self] in
                    let route = MobileUPRoute(
                        mid: follower.mid,
                        name: follower.name,
                        avatarURL: follower.avatarURL
                    )
                    self?.navigationController?.pushViewController(MobileUpSpaceViewController(route: route), animated: true)
                }
                contentStack.addArrangedSubview(row)
            }
            let foot = InfiniteFooterView { [weak self] in
                guard let self else { return }
                Task { await self.model.loadMoreFollowers() }
            }
            foot.update(
                isLoading: model.isLoadingFollowers || model.followersPager.isLoadingMore,
                hasMore: model.followersPager.hasMore,
                failed: model.followersPager.failed
            )
            footer = foot
            contentStack.addArrangedSubview(foot)
        }
    }

    private func makeLoadingView() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = AppThemeUI.brand
        spinner.startAnimating()
        container.addSubview(spinner)
        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 110),
            spinner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: container.topAnchor, constant: 50),
        ])
        return container
    }

    private func makeTotalHeader() -> UIView {
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        let label = UILabel(
            text: "共 \(MobileFormat.count(model.followersTotal)) 位粉丝",
            font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular),
            color: AppThemeUI.secondary
        )
        wrap.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(lessThanOrEqualTo: wrap.trailingAnchor, constant: -4),
            label.topAnchor.constraint(equalTo: wrap.topAnchor),
            label.bottomAnchor.constraint(equalTo: wrap.bottomAnchor),
        ])
        return wrap
    }
}

// MARK: - 滚动分页

extension MobileFollowersViewController: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard let footer, model.hasAccount else { return }
        let remaining = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        guard remaining < 200 else { return }
        footer.triggerIfNeeded()
    }
}
