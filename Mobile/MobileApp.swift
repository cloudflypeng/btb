import UIKit

/// 纯 UIKit 入口：AppDelegate + SceneDelegate（不再用 SwiftUI 的 `@main App`）。
@main
final class BTBAppDelegate: UIResponder, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UserDefaults.standard.set("didFinish", forKey: "btb.debug.app")
        _ = Perf.processStart
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        UserDefaults.standard.set("configuring", forKey: "btb.debug.config")
        let configuration = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = BTBSceneDelegate.self
        return configuration
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { MobileOrientation.shared.mask }
    }
}

final class BTBSceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    override init() {
        super.init()
        UserDefaults.standard.set("sceneInit", forKey: "btb.debug.sceneinit")
    }

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        UserDefaults.standard.set("willConnect", forKey: "btb.debug.scene")
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = AppleUI.bg
        window.rootViewController = MobileRootViewController()
        window.makeKeyAndVisible()
        self.window = window
        UserDefaults.standard.set("willConnect", forKey: "btb.debug.scene")
    }
}
