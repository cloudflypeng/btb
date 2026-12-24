import UIKit

/// 话题广场（UIKit 版）：自绘页头（20 bold 标题「话题」+ 刷新圆钮）+ 分隔线 + 双列话题卡。
/// 系统导航栏 inline、空标题（返回用系统 chevron）。
final class MobileTopicSquareViewController: UIViewController {

    private var model: AppModel { MobileUIShell.shared.model }

    private let header = UIView()
    private let dividerView = UIView()
    private let scrollView = discoverScrollView()
    private var refreshButton: RefreshCircleButton!
    private let errorHost = UIView()
    private let contentHost = UIView()

    private var errorSignature = "\u{0}"
    private var contentSignature = "\u{0}"
    private var errorView: ErrorBannerView?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background

        buildHeader()
        buildScroll()
        armModel()
        applyModel()

        Task { [weak self] in
            await self?.model.loadTopicSquare()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    // MARK: 页头（标题 20 bold + 刷新圆钮）

    private func buildHeader() {
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)

        let titleLabel = UILabel(
            text: "话题",
            font: AppleUI.font(size: 20, weight: .bold),
            color: AppThemeUI.text
        )
        header.addSubview(titleLabel)

        refreshButton = RefreshCircleButton { [weak self] in
            guard let self else { return }
            Task { [weak self] in
                await self?.model.loadTopicSquare(force: true)
                self?.applyModel()
            }
        }
        header.addSubview(refreshButton)

        let divider = dividerView
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = UIColor.separator
        divider.alpha = 0.5
        divider.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        view.addSubview(divider)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 54),

            refreshButton.topAnchor.constraint(equalTo: header.topAnchor, constant: 2),
            refreshButton.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10),
            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: refreshButton.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: refreshButton.leadingAnchor, constant: -8),

            divider.topAnchor.constraint(equalTo: header.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    // MARK: 滚动内容

    private func buildScroll() {
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: dividerView.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(handleRefresh(_:)), for: .valueChanged)
        scrollView.refreshControl = refresh

        errorHost.translatesAutoresizingMaskIntoConstraints = false
        errorHost.isHidden = true
        contentHost.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [errorHost, contentHost])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        discoverPinScrollContent(
            stack,
            in: scrollView,
            horizontalInset: 14,
            topInset: 10,
            bottomInset: 24
        )
    }

    // MARK: 观察

    private func armModel() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.topicSquare
            _ = self.model.isLoadingTopicSquare
            _ = self.model.topicSquareError
            _ = self.model.topicSquareLoaded
        }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        let busy = model.isLoadingTopicSquare
        if busy {
            refreshButton.isEnabled = false
            refreshButton.alpha = 1
        } else if !refreshButton.isEnabled {
            refreshButton.unlock()
            refreshButton.alpha = 1
        }

        applyError()
        applyContent()
    }

    private func applyError() {
        let error = model.topicSquare.isEmpty ? model.topicSquareError : nil
        let signature = error ?? ""
        guard signature != errorSignature else { return }
        errorSignature = signature

        errorView?.removeFromSuperview()
        errorView = nil
        errorHost.subviews.forEach { $0.removeFromSuperview() }

        guard let error else {
            errorHost.isHidden = true
            return
        }
        errorHost.isHidden = false
        let banner = ErrorBannerView(text: error) { [weak self] in
            Task { await self?.model.loadTopicSquare(force: true) }
        }
        errorHost.addFilling(banner)
        errorView = banner
    }

    private func applyContent() {
        let items = model.topicSquare
        let ids = items.map { "\($0.id)#\($0.name)" }.joined(separator: ",")
        let signature = "\(model.isLoadingTopicSquare)|\(model.topicSquareLoaded)|\(model.topicSquareError == nil ? "ok" : "err")|\(ids)"
        guard signature != contentSignature else { return }
        contentSignature = signature

        contentHost.subviews.forEach { $0.removeFromSuperview() }

        if model.isLoadingTopicSquare && items.isEmpty {
            let spinner = TopicCenteredSpinnerView(topPadding: 80)
            contentHost.addFilling(spinner)
        } else if items.isEmpty {
            if model.topicSquareLoaded, model.topicSquareError == nil {
                let empty = EmptyStateView(
                    icon: "number",
                    title: "暂无话题",
                    message: "稍后刷新试试",
                    iconSize: 32,
                    verticalPadding: 80
                )
                contentHost.addFilling(empty)
            }
        } else {
            let grid = TopicSquareGridView(items: items) { [weak self] topic in
                self?.navigationController?.pushViewController(
                    MobileTopicViewController(topic: topic),
                    animated: true
                )
            }
            contentHost.addFilling(grid)
        }
    }

    @objc private func handleRefresh(_ sender: UIRefreshControl) {
        Task { [weak self, weak sender] in
            await self?.model.loadTopicSquare(force: true)
            sender?.endRefreshing()
        }
    }
}
