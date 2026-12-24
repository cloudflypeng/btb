import UIKit

/// 专栏正文页（UIKit 版，对应 `MobileArticleView`）：
/// 系统导航栏标题「专栏」（inline）+ WKWebView 渲染 `ArticleHTMLBuilder` 的 HTML；
/// 加载中转圈 +「正在加载专栏…」，失败显示空态与「重试」。
final class MobileArticleViewController: UIViewController {

    private let articleID: Int64
    private let model = MobileUIShell.shared.model

    private let webHost = UIView()
    private var webView: ArticleWebView?
    private let loadingStack = UIStackView()
    private let errorContainer = UIView()
    private var errorSignature = ""

    private var lastCoreState: CoreState?
    private var didRequestInitial = false

    init(articleID: Int64) {
        self.articleID = articleID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        navigationItem.title = "专栏"
        navigationItem.largeTitleDisplayMode = .never

        buildWeb()
        buildLoading()
        buildError()
        armObservation()
        apply()

        Task { [weak self] in
            guard let self else { return }
            if self.model.activeArticleID != self.articleID {
                self.model.openArticle(id: self.articleID)
            } else if self.model.articleDetail == nil, !self.model.isLoadingArticle {
                await self.model.loadArticle(id: self.articleID)
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent || navigationController?.isBeingDismissed == true {
            if model.activeArticleID == articleID {
                model.closeArticle()
            }
        }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            apply()
        }
    }

    // MARK: - 构建

    private func buildWeb() {
        webHost.translatesAutoresizingMaskIntoConstraints = false
        webHost.isHidden = true
        view.addSubview(webHost)
        let web = ArticleWebView { url in
            UIApplication.shared.open(url)
        }
        webHost.addFilling(web)
        webView = web
        NSLayoutConstraint.activate([
            webHost.topAnchor.constraint(equalTo: view.topAnchor),
            webHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func buildLoading() {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()
        let label = UILabel(text: "正在加载专栏…", font: AppleUI.font(size: 13, weight: .regular), color: AppThemeUI.secondary, alignment: .center)
        loadingStack.axis = .vertical
        loadingStack.alignment = .center
        loadingStack.spacing = 12
        loadingStack.translatesAutoresizingMaskIntoConstraints = false
        loadingStack.addArrangedSubview(spinner)
        loadingStack.addArrangedSubview(label)
        view.addSubview(loadingStack)
        NSLayoutConstraint.activate([
            loadingStack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingStack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
        ])
    }

    private func buildError() {
        errorContainer.translatesAutoresizingMaskIntoConstraints = false
        errorContainer.isHidden = true
        view.addSubview(errorContainer)
        NSLayoutConstraint.activate([
            errorContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            errorContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            errorContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            errorContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func rebuildError(message: String) {
        errorContainer.subviews.forEach { $0.removeFromSuperview() }
        let empty = EmptyStateView(
            icon: "doc.text",
            title: "专栏加载失败",
            message: message,
            iconSize: 32,
            verticalPadding: 80
        )

        let retry = ActionControl(pressScale: 0.96, haptic: false) { [weak self] in
            guard let self else { return }
            Task { await self.model.loadArticle(id: self.articleID, force: true) }
        }
        retry.backgroundColor = AppThemeUI.selected
        retry.layer.cornerRadius = 20
        retry.layer.cornerCurve = .continuous
        retry.isAccessibilityElement = true
        retry.accessibilityLabel = "重试"
        retry.accessibilityTraits = .button
        let retryLabel = UILabel(
            text: "重试",
            font: AppleUI.font(size: 14, weight: .semibold),
            color: AppThemeUI.selectedText
        )
        retryLabel.isUserInteractionEnabled = false
        retry.addFilling(retryLabel, insets: UIEdgeInsets(top: 0, left: 22, bottom: 0, right: 22))
        NSLayoutConstraint.activate([
            retry.heightAnchor.constraint(equalToConstant: 40),
        ])

        let stack = UIStackView(arrangedSubviews: [empty, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        errorContainer.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: errorContainer.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: errorContainer.centerYAnchor, constant: -30),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: errorContainer.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: errorContainer.trailingAnchor, constant: -10),
        ])
    }

    // MARK: - 观察

    private func armObservation() {
        observeModel({ [weak self] in
            guard let self else { return }
            _ = self.model.coreState
            _ = self.model.activeArticleID
            _ = self.model.articleDetail
            _ = self.model.isLoadingArticle
            _ = self.model.articleError
        }, onChange: { [weak self] in
            self?.armObservation()
            self?.apply()
        })
    }

    private func apply() {
        let core = model.coreState
        if core == .ready, lastCoreState != .ready {
            if model.activeArticleID == articleID,
               model.articleDetail?.id != articleID,
               !model.isLoadingArticle,
               model.articleError == nil {
                Task { await model.loadArticle(id: articleID) }
            }
        }
        lastCoreState = core

        if let detail = model.articleDetail, detail.id == articleID {
            webHost.isHidden = false
            loadingStack.isHidden = true
            errorContainer.isHidden = true
            let isDark = traitCollection.userInterfaceStyle == .dark
            let html = ArticleHTMLBuilder.html(for: detail, isDark: isDark, compact: true)
            webView?.load(html: html)
        } else if let error = model.articleError {
            webHost.isHidden = true
            loadingStack.isHidden = true
            errorContainer.isHidden = false
            if error != errorSignature {
                errorSignature = error
                rebuildError(message: error)
            }
        } else {
            webHost.isHidden = true
            loadingStack.isHidden = false
            errorContainer.isHidden = true
        }
    }
}
