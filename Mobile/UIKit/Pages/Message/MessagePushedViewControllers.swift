import UIKit

// MARK: - 系统通知页（BiliSystemMessagePage 的 UIKit 版）

/// 系统通知详情：源里 `.toolbar(.hidden, for: .navigationBar)` → 隐藏系统导航栏 + 自绘页头
/// （居中「系统通知」18 semibold + 左返回 chevron.left 20 medium）。
final class MessageSystemViewController: UIViewController {
    private let item: BiliMessageItem
    private let summaryLabel = UILabel()

    init(item: BiliMessageItem) {
        self.item = item
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background

        let header = MessageTopHeaderView(
            title: "系统通知",
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary,
            showsBack: true,
            trailingInset: 4,
            onBack: { [weak self] in self?.goBack() }
        )
        view.addSubview(header)

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        view.addSubview(scrollView)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        if let title = item.systemTitle, !title.isEmpty {
            stack.addArrangedSubview(UILabel(
                text: title,
                font: AppleUI.Semantic.heroTitle,
                color: AppleUI.Role.textPrimary,
                lines: 0
            ))
        }

        summaryLabel.numberOfLines = 0
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        applySummary()
        stack.addArrangedSubview(summaryLabel)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: AppleUI.Metric.pageMargin),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -AppleUI.Metric.pageMargin * 2),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        applySummary()
    }

    private func applySummary() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        summaryLabel.attributedText = NSAttributedString(
            string: item.summary,
            attributes: [
                .font: AppleUI.font(AppleUI.Typeface.body),
                .foregroundColor: AppleUI.Role.textPrimary,
                .paragraphStyle: paragraph,
            ]
        )
    }

    private func goBack() {
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}

// MARK: - 新增粉丝页（BiliNewFollowersPage 的 UIKit 版：入口位 + 空态）

final class MessageNewFollowersViewController: UIViewController {
    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppleUI.Role.background

        let header = MessageTopHeaderView(
            title: "新增粉丝",
            font: AppleUI.Semantic.sectionTitle,
            color: AppleUI.Role.textPrimary,
            showsBack: true,
            trailingInset: 4,
            onBack: { [weak self] in self?.goBack() }
        )
        view.addSubview(header)

        let state = MessageStateView(
            icon: "person.2",
            title: "暂无新增粉丝",
            message: "在「我的 · 粉丝」可以看到完整粉丝列表"
        )
        view.addSubview(state)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            state.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 160),
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    private func goBack() {
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}
