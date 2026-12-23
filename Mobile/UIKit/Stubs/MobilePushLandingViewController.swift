import UIKit

/// 推送页（批次三规格 §5，UIKit 版）：统一页头 + 占位推送列表
/// （图标 32 圆角 8 + 标题 + 时间 + 箭头，行高 64）。
final class MobilePushLandingViewController: UIViewController {

    private let contentHost = UIView()
    private var header: LandingHeaderView!

    private var entries: [PlaceholderData.PushEntry] = []
    private var isLoading = true
    private var contentSignature = "\u{0}"
    private var loadTask: Task<Void, Never>?

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = BiliUI.canvas

        header = LandingHeaderView(title: "推送", onBack: { [weak self] in
            self?.goBack()
        })
        view.addSubview(header)

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(contentHost)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentHost.topAnchor.constraint(equalTo: header.bottomAnchor),
            contentHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        render()
        loadTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, let self else { return }
            self.entries = PlaceholderData.pushEntries
            self.isLoading = false
            self.render()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    private func goBack() {
        if let nav = navigationController, nav.viewControllers.first !== self {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    // MARK: 渲染

    private func render() {
        let ids = entries.map(\.id).map(String.init).joined(separator: ",")
        let signature = "\(LandingDebug.state ?? "")|\(isLoading)|\(entries.count)|\(ids)"
        guard signature != contentSignature else { return }
        contentSignature = signature

        contentHost.subviews.forEach { $0.removeFromSuperview() }

        if LandingDebug.forceError {
            pinState(LandingErrorView { [weak self] in
                Task { await self?.reload() }
            })
        } else if LandingDebug.forceEmpty {
            pinState(emptyState())
        } else if isLoading {
            pinTop(PushLandingSkeletonView())
        } else if entries.isEmpty {
            pinState(emptyState())
        } else {
            pinFilling(makeList())
        }
    }

    private func emptyState() -> UIView {
        LandingStateView(
            icon: "bell",
            title: LandingCopy.pushEmptyTitle,
            subtitle: LandingCopy.pushEmptyAction
        )
    }

    private func pinState(_ state: UIView) {
        state.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: contentHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
        ])
    }

    private func pinTop(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: contentHost.topAnchor),
            child.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
        ])
    }

    private func pinFilling(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: contentHost.topAnchor),
            child.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            child.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
        ])
    }

    private func makeList() -> UIView {
        let scroll = discoverScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0

        let band = UIView()
        band.translatesAutoresizingMaskIntoConstraints = false
        band.backgroundColor = BiliUI.canvasAlt
        band.heightAnchor.constraint(equalToConstant: 10).isActive = true
        stack.addArrangedSubview(band)

        for (index, entry) in entries.enumerated() {
            stack.addArrangedSubview(PushLandingRowView(entry: entry))
            if index < entries.count - 1 {
                stack.addArrangedSubview(discoverHairline(leading: 50))
            }
        }

        discoverPinScrollContent(stack, in: scroll)
        return scroll
    }

    // MARK: 重试

    private func reload() async {
        try? await Task.sleep(nanoseconds: 200_000_000)
        entries = PlaceholderData.pushEntries
        isLoading = false
        render()
    }
}
