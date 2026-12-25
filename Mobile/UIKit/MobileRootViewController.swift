import UIKit

/// UIKit 外壳共享的对象：模型、路由、播放页入口。
@MainActor
final class MobileUIShell {
    static let shared = MobileUIShell()

    let model = AppModel(transport: MobileCoreTransportFactory.make())
    let legacyRouter = MobileRouter()

    weak var root: MobileRootViewController?

    /// 打开播放页（UIKit 版）。
    func presentPlayer(_ video: VideoItem) {
        guard let root, !root.isShowingPlayer else { return }
        let player = MobilePlayerViewController(video: video, model: model)
        guard let nav = root.selectedViewController as? UINavigationController else { return }
        player.hidesBottomBarWhenPushed = nav.viewControllers.count == 1
        player.onClose = { [weak self] in
            self?.legacyRouter.isPlayerPresented = false
        }
        nav.pushViewController(player, animated: true)
    }

    /// 打开登录页（UIKit 版）。
    func presentLogin(from presenter: UIViewController) {
        let login = MobileLoginViewController()
        login.modalPresentationStyle = .pageSheet
        presenter.present(login, animated: true)
    }

    /// 打开消息页（消息不再是 Tab，按普通页 push；深链也走这里）。
    func openMessages() {
        root?.openMessages()
    }
}

/// 根容器（UIKit）：系统原生标签栏（UITabBarController）+ 四个 Tab + 启动遮罩 + toast。
///
/// 2026-12-24：底部标签栏改用系统原生组件——根容器是 `UITabBarController`，
/// 四个 tab 各自一个 `UINavigationController`；iOS 26+ 由系统给 Liquid Glass 悬浮标签栏，
/// 低版本回落系统传统标签栏。自绘的胶囊 TabBar 已删除。
///
/// 2026-12-24（规格 §11）：标签栏 5 → 4，「消息」不再是 Tab，入口移到「我的」页的行内；
/// 消息页改为被 push 的普通页（深链仍直达：推送 / 分享回流都走 `openMessages()`）。
final class MobileRootViewController: UITabBarController {

    private let shell = MobileUIShell.shared
    private var model: AppModel { shell.model }
    private var router: MobileRouter { shell.legacyRouter }

    private var launchOverlay: UIView?
    private var toastView: UIView?
    private var toastLabel: UILabel?
    private var loginSheetPresented = false
    /// 四个 Tab 各自的导航控制器（按 Tab 索引）。
    private var tabNavigations: [MobileTab: UINavigationController] = [:]
    /// 深链来得太早（根控制器还没上屏）时先记下，等上屏后再开消息页。
    private var pendingMessagesOpen = false

    private var legacyTabBarHidden = false

    var isShowingPlayer: Bool {
        (selectedViewController as? UINavigationController)?.topViewController is MobilePlayerViewController
    }

    /// 供首页等子页切 Tab。
    func showTab(_ tab: MobileTab) { select(tab) }

    /// 推入搜索页（UIKit 版）。
    func pushSearch(from nav: UINavigationController) {
        nav.pushViewController(MobileSearchViewController(), animated: true)
    }

    /// 旧名字保留（首页仍按这个名字调用）。
    func pushLegacySearch(from nav: UINavigationController) {
        pushSearch(from: nav)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        UserDefaults.standard.set("viewDidLoad", forKey: "btb.debug.root")
        view.backgroundColor = AppleUI.bg

        buildTabs()
        applyTabBarAppearance()

        shell.root = self
        MobileUIShell.shared.legacyRouter.isPlayerPresented = false
        MobileRouter.onOpenVideo = { [weak self] video in
            self?.shell.presentPlayer(video)
        }

        armModel()
        applyModel()

        // 启动核心。
        Task { [weak self] in
            guard let self else { return }
            await self.model.start()
        }

        // DEBUG：模拟器自动化入口（与旧 MobileRootView 的约定一致）。
        #if DEBUG
        applyDebugLaunchOptions()
        #endif
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UserDefaults.standard.set("viewDidAppear \(view.window != nil) \(view.subviews.count)", forKey: "btb.debug.appear")
        // 深链早于上屏：现在补开消息页。
        if pendingMessagesOpen {
            DispatchQueue.main.async { [weak self] in self?.openMessages() }
        }
    }

    // MARK: - 消息页入口（消息不再是 Tab）

    /// 打开消息页：按「我的」Tab 的导航栈 push 消息页，返回即回「我的」（规格 §11.4）。
    /// 深链（推送通知 / 分享回流等）与「我的」页的入口行都走这里。
    func openMessages() {
        guard isViewLoaded, view.window != nil else {
            pendingMessagesOpen = true
            return
        }
        pendingMessagesOpen = false
        guard let nav = tabNavigations[.profile] else { return }
        // 消息页挂在「我的」栈上，所以先切到「我的」再 push。
        select(.profile, animated: false)
        if let existing = nav.viewControllers.first(where: { $0 is MobileMessageViewController }) {
            nav.popToViewController(existing, animated: false)
            return
        }
        nav.pushViewController(MobileMessageViewController(), animated: true)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateToastPosition()
    }

    // MARK: - Tab 容器

    private func buildTabs() {
        let tabs: [MobileTab] = MobileTab.allCases
        var controllers: [UIViewController] = []
        for tab in tabs {
            let nav: UINavigationController
            switch tab {
            case .home:
                nav = makeHomeTab()
            case .dynamic:
                nav = makeTab(MobileDynamicViewController())
            case .discover:
                nav = makeTab(MobileDiscoverViewController())
            case .profile:
                nav = makeTab(MobileProfileViewController())
            }
            controllers.append(nav)
            tabNavigations[tab] = nav
            let item = UITabBarItem(
                title: tab.title,
                image: tab.symbol.flatMap { UIImage(systemName: $0) },
                selectedImage: nil
            )
            item.accessibilityLabel = "\(tab.title)，标签页"
            // 标签项挂在各自的导航控制器上（不能直接改 tabBarController.tabBar.items）。
            nav.tabBarItem = item
        }
        viewControllers = controllers
        tabBar.tintColor = AppleUI.accent
        tabBar.unselectedItemTintColor = AppleUI.label3
        selectedIndex = 0
    }

    /// 标签栏外观：只改 tint（选中淡粉 / 未选中系统灰阶），背景与材质交给系统。
    private func applyTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.stackedLayoutAppearance.normal.iconColor = AppleUI.label3
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: AppleUI.label3]
        appearance.stackedLayoutAppearance.selected.iconColor = AppleUI.accent
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: AppleUI.accent]
        appearance.inlineLayoutAppearance.normal.iconColor = AppleUI.label3
        appearance.inlineLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: AppleUI.label3]
        appearance.inlineLayoutAppearance.selected.iconColor = AppleUI.accent
        appearance.inlineLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: AppleUI.accent]
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
    }

    private func makeHomeTab() -> UINavigationController {
        let home = MobileHomeViewController(shell: shell)
        let nav = UINavigationController(rootViewController: home)
        nav.navigationBar.prefersLargeTitles = true
        nav.delegate = self
        nav.setNavigationBarHidden(true, animated: false)
        return nav
    }

    /// 每个 Tab 一个 UINavigationController：根页隐藏系统导航栏、自绘页头；
    /// 被推入的二级页按各自页面决定是否显示系统导航栏（大标题 / inline）。
    private func makeTab(_ root: UIViewController) -> UINavigationController {
        let nav = UINavigationController(rootViewController: root)
        nav.navigationBar.prefersLargeTitles = true
        nav.delegate = self
        nav.setNavigationBarHidden(true, animated: false)
        return nav
    }

    private func select(_ tab: MobileTab, animated: Bool = true) {
        guard let index = MobileTab.allCases.firstIndex(of: tab) else { return }
        if selectedIndex == index { return }
        selectedIndex = index
    }

    /// 推入二级页时收起系统标签栏（与之前自绘胶囊的行为一致）。
    private func updateTabBarVisibility() {
        let nav = viewControllers?[selectedIndex] as? UINavigationController
        let pushed = (nav?.viewControllers.count ?? 0) > 1
        tabBar.isHidden = pushed || legacyTabBarHidden
    }

    // MARK: - 模型观察

    private func readModel() {
        _ = model.coreState
        _ = model.videos.count
        _ = model.errorMessage
        _ = model.toastMessage
        _ = model.isLoginSheetPresented
        _ = model.hasAccount
        _ = model.activeAccount?.mid
        _ = router.tabBarHidden
    }

    private func armModel() {
        observeModel({ [weak self] in self?.readModel() }, onChange: { [weak self] in
            self?.armModel()
            self?.applyModel()
        })
    }

    private func applyModel() {
        // 启动遮罩
        switch model.coreState {
        case .ready:
            hideLaunchOverlay()
        case .starting where !model.videos.isEmpty:
            hideLaunchOverlay()
        case .starting:
            showLaunchOverlay(failure: nil)
        case .failed(let message):
            showLaunchOverlay(failure: message)
        }

        // 底栏隐藏（推入页盖住底栏时）
        if legacyTabBarHidden != router.tabBarHidden {
            legacyTabBarHidden = router.tabBarHidden
            updateTabBarVisibility()
        }

        // toast
        if let text = model.toastMessage {
            showToast(text)
        } else {
            hideToast()
        }

        // 登录 sheet
        if model.isLoginSheetPresented {
            if !loginSheetPresented, !isShowingPlayer {
                loginSheetPresented = true
                let login = MobileLoginViewController()
                login.modalPresentationStyle = .pageSheet
                present(login, animated: true)
            }
        } else if loginSheetPresented {
            loginSheetPresented = false
            if let presented = presentedViewController, !(presented is MobilePlayerViewController) {
                presented.dismiss(animated: true)
            }
        }
    }

    // MARK: - 启动遮罩

    private func showLaunchOverlay(failure: String?) {
        if let existing = launchOverlay {
            if failure != nil, existing.tag != 2 { existing.removeFromSuperview(); launchOverlay = nil } else { return }
        }
        let overlay = UIView()
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.backgroundColor = AppThemeUI.background
        overlay.tag = failure == nil ? 1 : 2
        view.addSubview(overlay)
        view.bringSubviewToFront(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let mark = AppMarkView(size: 64)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(stack)
        stack.addArrangedSubview(mark)
        stack.setCustomSpacing(16, after: mark)

        if let failure {
            let title = UILabel(text: "无法连接核心服务", font: .systemFont(ofSize: 21, weight: .bold), color: AppThemeUI.text, lines: 0, alignment: .center)
            let message = UILabel(text: failure, font: .systemFont(ofSize: 13), color: AppThemeUI.secondary, lines: 0, alignment: .center)
            message.preferredMaxLayoutWidth = view.bounds.width - 68
            let retry = UIButton(type: .system)
            retry.setTitle("重新连接", for: .normal)
            retry.setTitleColor(.white, for: .normal)
            retry.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            retry.backgroundColor = AppThemeUI.brand
            retry.layer.cornerRadius = 21
            retry.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                retry.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
                retry.heightAnchor.constraint(equalToConstant: 42),
            ])
            retry.contentEdgeInsets = UIEdgeInsets(top: 0, left: 22, bottom: 0, right: 22)
            retry.addAction(UIAction { [weak self] _ in
                Task { await self?.model.restartCore() }
            }, for: .touchUpInside)
            stack.addArrangedSubview(title)
            stack.addArrangedSubview(message)
            stack.addArrangedSubview(retry)
            stack.setCustomSpacing(8, after: title)
            stack.setCustomSpacing(16, after: message)
        } else {
            let title = UILabel(text: "BTB", font: .systemFont(ofSize: 26, weight: .bold), color: AppThemeUI.text, alignment: .center)
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = AppThemeUI.brand
            spinner.startAnimating()
            let message = UILabel(text: "正在连接核心服务…", font: .systemFont(ofSize: 13), color: AppThemeUI.secondary, alignment: .center)
            stack.addArrangedSubview(title)
            stack.addArrangedSubview(spinner)
            stack.addArrangedSubview(message)
            stack.setCustomSpacing(8, after: title)
            stack.setCustomSpacing(8, after: spinner)
        }
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
        ])
        launchOverlay = overlay
    }

    private func hideLaunchOverlay() {
        guard let overlay = launchOverlay else { return }
        launchOverlay = nil
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2, animations: {
            overlay.alpha = 0
        }, completion: { _ in overlay.removeFromSuperview() })
    }

    // MARK: - Toast

    private func showToast(_ text: String) {
        if let existing = toastView, let label = toastLabel {
            label.text = text
            if existing.isHidden {
                existing.isHidden = false
                UIView.animate(withDuration: 0.2) { existing.alpha = 1 }
            }
            return
        }
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.backgroundColor = UIColor.black.withAlphaComponent(0.82)
        box.layer.cornerRadius = 19
        box.layer.cornerCurve = .continuous
        box.isUserInteractionEnabled = false
        view.addSubview(box)
        let label = UILabel(text: text, font: .systemFont(ofSize: 13, weight: .medium), color: .white)
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            box.heightAnchor.constraint(equalToConstant: 38),
            box.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            box.bottomAnchor.constraint(equalTo: tabBar.topAnchor, constant: -8),
        ])
        toastView = box
        toastLabel = label
        box.alpha = 0
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2) { box.alpha = 1 }
    }

    private func hideToast() {
        guard let box = toastView else { return }
        toastView = nil
        toastLabel = nil
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2, animations: {
            box.alpha = 0
        }, completion: { _ in box.removeFromSuperview() })
    }

    private func updateToastPosition() {
        // 约束已经绑定到 tabBar.topAnchor，无需额外处理。
    }

    // MARK: - DEBUG 自动化

    #if DEBUG
    private func debugOption(_ key: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-\(key)"), index + 1 < arguments.count {
            return arguments[index + 1]
        }
        return ProcessInfo.processInfo.environment[key]
    }

    private func applyDebugLaunchOptions() {
        if let tab = debugOption("BTB_MOBILE_TAB") {
            switch tab {
            case "home": select(.home)
            case "dynamic": select(.dynamic)
            case "discover": select(.discover)
            case "messages": openMessages()
            case "profile": select(.profile)
            default: break
            }
        }
        var didAutoOpen = false
        let autoOpen = debugOption("BTB_AUTO_OPEN") == "1"
        let openBVID = debugOption("BTB_MOBILE_OPEN_BVID")
        if autoOpen || (openBVID?.isEmpty == false) {
            armForDebugOpen(didAutoOpen: &didAutoOpen)
        }
    }

    private var debugOpenArmed = false

    private func armForDebugOpen(didAutoOpen: inout Bool) {
        guard !debugOpenArmed else { return }
        debugOpenArmed = true
        observeModel({ [weak self] in
            _ = self?.model.coreState
            _ = self?.model.videos.first
        }, onChange: { [weak self] in
            self?.runDebugOpen()
        })
    }

    private func runDebugOpen() {
        guard model.coreState == .ready else { armForDebugOpenAgain(); return }
        if let bvid = debugOption("BTB_MOBILE_OPEN_BVID"), !bvid.isEmpty {
            shell.presentPlayer(VideoItem(bvid: bvid))
            return
        }
        guard let first = model.videos.first else { armForDebugOpenAgain(); return }
        let delay = UInt64(Int(debugOption("BTB_AUTO_OPEN_DELAY") ?? "") ?? 500) * 1_000_000
        model.prefetchPlayback(first)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            self?.shell.presentPlayer(first)
            if let closeMS = Int(self?.debugOption("BTB_AUTO_CLOSE") ?? ""), closeMS > 0 {
                try? await Task.sleep(nanoseconds: UInt64(closeMS) * 1_000_000)
                self?.dismiss(animated: true)
            }
        }
    }

    private func armForDebugOpenAgain() {
        observeModel({ [weak self] in
            _ = self?.model.coreState
            _ = self?.model.videos.first
        }, onChange: { [weak self] in self?.runDebugOpen() })
    }
    #endif
}

extension MobileRootViewController: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation, from fromVC: UIViewController, to toVC: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        guard operation == .pop, let driver = (fromVC as? MobilePlayerViewController)?.returnDriver else { return nil }
        return PlayerReturnAnimation(driver)
    }

    func navigationController(_ navigationController: UINavigationController, interactionControllerFor animationController: UIViewControllerAnimatedTransitioning) -> UIViewControllerInteractiveTransitioning? {
        (animationController as? PlayerReturnAnimation)?.driver
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        updateTabBarVisibility()
    }
}



@MainActor
private final class PlayerReturnAnimation: NSObject, UIViewControllerAnimatedTransitioning {
    let driver: UIPercentDrivenInteractiveTransition
    init(_ driver: UIPercentDrivenInteractiveTransition) { self.driver = driver }
    func transitionDuration(using context: UIViewControllerContextTransitioning?) -> TimeInterval { 0.32 }
    func animateTransition(using context: UIViewControllerContextTransitioning) {
        guard let front = context.view(forKey: .from), let back = context.view(forKey: .to), let target = context.viewController(forKey: .to) else { context.completeTransition(false); return }
        let width = context.containerView.bounds.width
        back.frame = context.finalFrame(for: target)
        context.containerView.insertSubview(back, belowSubview: front)
        let shade = UIView(frame: back.bounds)
        shade.backgroundColor = .black
        shade.alpha = 0.18
        back.addSubview(shade)
        if !UIAccessibility.isReduceMotionEnabled { back.transform = CGAffineTransform(translationX: -width * 0.25, y: 0) }
        UIView.animate(withDuration: transitionDuration(using: context), delay: 0, options: .curveLinear) {
            front.transform = CGAffineTransform(translationX: width, y: 0)
            back.transform = .identity
            shade.alpha = 0
        } completion: { _ in
            let completed = !context.transitionWasCancelled
            shade.removeFromSuperview()
            back.transform = .identity
            context.completeTransition(completed)
            front.transform = .identity
        }
    }
}
