import UIKit

/// 登录 sheet（`MobileLoginView` 的 UIKit 版）。
///
/// 由根控制器以 `.pageSheet` 直接 present；内部嵌一个子 `UINavigationController`
/// 承载系统导航栏（标题「账号」inline + 右上「完成」）和登录表单。
/// 关闭时只改 `model.isLoginSheetPresented = false`，由根控制器负责 dismiss；
/// 下拉关闭时同样把该标记复位。
final class MobileLoginViewController: UIViewController, UIAdaptivePresentationControllerDelegate {

    private let content = LoginSheetContentViewController()
    private lazy var navigation: UINavigationController = {
        let nav = UINavigationController(rootViewController: content)
        nav.navigationBar.prefersLargeTitles = false
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppThemeUI.background
        appearance.shadowColor = BiliUI.line
        appearance.titleTextAttributes = [
            .foregroundColor: AppThemeUI.text,
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold),
        ]
        nav.navigationBar.standardAppearance = appearance
        nav.navigationBar.scrollEdgeAppearance = appearance
        nav.navigationBar.compactAppearance = appearance
        nav.navigationBar.tintColor = AppThemeUI.text
        return nav
    }()

    init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        content.presentingHost = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppThemeUI.background
        addChild(navigation)
        view.addFilling(navigation.view)
        navigation.didMove(toParent: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentationController?.delegate = self
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        let model = MobileUIShell.shared.model
        if model.isLoginSheetPresented {
            model.isLoginSheetPresented = false
        }
    }
}
