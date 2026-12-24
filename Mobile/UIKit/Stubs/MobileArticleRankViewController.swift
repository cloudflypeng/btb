import UIKit

/// 专栏排行榜（UIKit 版，对应 `MobileArticleRankView`）：
/// 系统导航栏（空标题、inline、系统返回）+ 内容区页头「专栏 N 篇 + 刷新」+ 排行行列表。
final class MobileArticleRankViewController: UIViewController {

    private let model = MobileUIShell.shared.model

    private let headerView = UIView()
    private let titleLabel = UILabel(text: "专栏", font: AppleUI.font(size: 20, weight: .bold), color: AppThemeUI.text)
    private let countLabel = UILabel(text: nil, font: AppleUI.font(size: 12, weight: .regular), color: AppThemeUI.secondary)
    private lazy var refreshButton = RefreshCircleButton { [weak self] in
        Task { [weak self] in
            await self?.model.loadArticleRank(force: true)
        }
    }

    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentHost = UIView()

    private var bodySignature = "\u{0}"
    private var lastCoreState: CoreState?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never

        buildHeader()
        buildScroll()
        armObservation()
        apply()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: - 构建

    private func buildHeader() {
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)

        titleLabel.isUserInteractionEnabled = false
        countLabel.isUserInteractionEnabled = false
        countLabel.isHidden = true
        headerView.addSubview(titleLabel)
        headerView.addSubview(countLabel)
        headerView.addSubview(refreshButton)

        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = AppThemeUI.divider
        view.addSubview(divider)

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: 54),

            titleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: refreshButton.centerYAnchor),

            countLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 10),
            countLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            countLabel.trailingAnchor.constraint(lessThanOrEqualTo: refreshButton.leadingAnchor, constant: -8),

            refreshButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -10),
            refreshButton.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 2),

            divider.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 0.5),
        ])
        divider.tag = 1001
        self.dividerView = divider
    }

    private weak var dividerView: UIView?

    private func buildScroll() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        refreshControl.tintColor = AppThemeUI.brand
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        scrollView.refreshControl = refreshControl

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentHost)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: dividerView!.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentHost.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentHost.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentHost.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    // MARK: - 观察

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.articleRank
            _ = self.model.isLoadingArticleRank
            _ = self.model.articleRankError
        }, onChange: { [weak self] in
            self?.armObservation()
            self?.apply()
        })
    }

    private func apply() {
        let core = model.coreState
        if core == .ready, lastCoreState != .ready, !model.articleRankLoaded {
            Task { await model.loadArticleRank() }
        }
        lastCoreState = core

        if model.isLoadingArticleRank {
            refreshButton.isEnabled = false
        } else {
            refreshButton.unlock()
        }

        countLabel.text = "\(model.articleRank.count) 篇"
        countLabel.isHidden = model.articleRank.isEmpty

        let rowsKey = model.articleRank.map {
            "\($0.id)|\($0.title)|\($0.summaryText)|\($0.publishedText)|\($0.authorName)|\($0.coverURL?.absoluteString ?? "")"
        }.joined(separator: "~")
        let signature = "\(model.isLoadingArticleRank)|\(model.articleRankError ?? "")|\(rowsKey)"
        guard signature != bodySignature else { return }
        bodySignature = signature
        rebuild()
    }

    private func rebuild() {
        let outer = UIStackView()
        outer.axis = .vertical
        outer.alignment = .fill
        outer.spacing = 2
        outer.translatesAutoresizingMaskIntoConstraints = false

        if let error = model.articleRankError {
            let banner = ErrorBannerView(text: error) { [weak self] in
                guard let self else { return }
                Task { await self.model.loadArticleRank(force: true) }
            }
            outer.addArrangedSubview(banner)
            outer.setCustomSpacing(8, after: banner)
        }

        if model.isLoadingArticleRank && model.articleRank.isEmpty {
            let host = UIView()
            host.translatesAutoresizingMaskIntoConstraints = false
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.color = AppThemeUI.brand
            spinner.startAnimating()
            host.addSubview(spinner)
            NSLayoutConstraint.activate([
                spinner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                spinner.topAnchor.constraint(equalTo: host.topAnchor, constant: 80),
                spinner.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            ])
            outer.addArrangedSubview(host)
        } else if model.articleRank.isEmpty {
            if model.articleRankError == nil {
                outer.addArrangedSubview(EmptyStateView(
                    icon: "doc.text",
                    title: "暂无专栏",
                    message: "稍后刷新试试",
                    iconSize: 32,
                    verticalPadding: 80
                ))
            }
        } else {
            for (index, article) in model.articleRank.enumerated() {
                let row = ArticleRankRowView(article: article, rank: index + 1) { [weak self] in
                    self?.openArticle(article.id)
                }
                outer.addArrangedSubview(row)
            }
        }

        contentHost.subviews.forEach { $0.removeFromSuperview() }
        contentHost.addFilling(outer, insets: UIEdgeInsets(top: 8, left: 14, bottom: 20, right: 14))
    }

    // MARK: - 交互

    private func openArticle(_ id: Int64) {
        navigationController?.pushViewController(MobileArticleViewController(articleID: id), animated: true)
    }

    @objc private func handleRefresh() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.model.loadArticleRank(force: true)
            MobileHaptics.refreshComplete()
            self.refreshControl.endRefreshing()
        }
    }
}
