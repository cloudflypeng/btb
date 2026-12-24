import UIKit
import UserNotifications

/// 纯 UIKit 入口：AppDelegate + SceneDelegate（不再用 SwiftUI 的 `@main App`）。
@main
final class BTBAppDelegate: UIResponder, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UserDefaults.standard.set("didFinish", forKey: "btb.debug.app")
        _ = Perf.processStart
        // 推送点进来的深链：点击通知直接开消息页（消息不再是 Tab，见规格 §11.4）。
        UNUserNotificationCenter.current().delegate = self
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

// MARK: - 深链：推送 → 消息页（规格 §11.4）

extension BTBAppDelegate: UNUserNotificationCenterDelegate {

    /// 点推送通知：消息类通知直接开消息页（消息页不是 Tab，按普通页 push）。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if BTBAppDelegate.isMessagePush(response.notification.request.content.userInfo) {
            MainActor.assumeIsolated { MobileUIShell.shared.openMessages() }
        }
        completionHandler()
    }

    /// 静默推送：同样是消息类就开消息页。
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        if BTBAppDelegate.isMessagePush(userInfo) {
            MainActor.assumeIsolated { MobileUIShell.shared.openMessages() }
        }
        completionHandler(.newData)
    }

    /// 推送负载里带消息类型才开消息页（兼容 type / kind / push_type / msg_type 几种字段名）。
    static func isMessagePush(_ userInfo: [AnyHashable: Any]) -> Bool {
        for key in ["type", "kind", "push_type", "msg_type", "msgType"] {
            guard let value = userInfo[key] as? String else { continue }
            let lowered = value.lowercased()
            if lowered.contains("message") || lowered.contains("msg") { return true }
        }
        return false
    }
}
