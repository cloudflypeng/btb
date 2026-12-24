import UIKit
import WebKit

// MARK: - 极验验证 sheet（GeetestCaptchaSheet + GeetestWebView 的 UIKit 版）

/// 安全验证 sheet：`UINavigationController` 包 `GeetestWebContentViewController`，
/// 标题「安全验证」inline + 右上「取消」，`.medium / .large` 两个 detent + 拖拽指示条。
final class GeetestCaptchaViewController: UINavigationController, UIAdaptivePresentationControllerDelegate {
    private let content: GeetestWebContentViewController

    init(
        challenge: SMSCaptchaChallenge,
        onSuccess: @escaping (String, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        let content = GeetestWebContentViewController(challenge: challenge)
        self.content = content
        super.init(rootViewController: content)
        content.onSuccess = onSuccess
        content.onCancel = onCancel
        modalPresentationStyle = .pageSheet
        configureSheet()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configureSheet() {
        guard let sheet = sheetPresentationController else { return }
        sheet.detents = [.medium(), .large()]
        sheet.prefersGrabberVisible = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureSheet()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentationController?.delegate = self
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        content.handleInteractiveDismiss()
    }
}

/// 极验 H5 容器：导航标题 + 取消按钮 + 透明 WKWebView（忽略底部安全区）。
final class GeetestWebContentViewController: UIViewController {
    var onSuccess: ((String, String) -> Void)?
    var onCancel: (() -> Void)?

    private let challenge: SMSCaptchaChallenge
    private var geetestView: GeetestWKWebView?
    private var didFinish = false

    init(challenge: SMSCaptchaChallenge) {
        self.challenge = challenge
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "安全验证"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "取消",
            style: .plain,
            target: self,
            action: #selector(cancelTapped)
        )

        let web = GeetestWKWebView(gt: challenge.gt, challenge: challenge.challenge)
        web.onResult = { [weak self] validate, seccode in
            self?.finishSuccess(validate: validate, seccode: seccode)
        }
        web.onError = { [weak self] _ in
            self?.finishCancel()
        }
        view.addFilling(web)
        geetestView = web
    }

    @objc private func cancelTapped() {
        finishCancel()
    }

    private func finishSuccess(validate: String, seccode: String) {
        guard !didFinish else { return }
        didFinish = true
        onSuccess?(validate, seccode)
        dismissSelf()
    }

    private func finishCancel() {
        guard !didFinish else { return }
        didFinish = true
        onCancel?()
        dismissSelf()
    }

    private func dismissSelf() {
        if let navigationController {
            navigationController.dismiss(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    /// 用户下拉关闭 sheet：等同取消（清掉 `smsCaptchaChallenge`）。
    func handleInteractiveDismiss() {
        guard !didFinish else { return }
        didFinish = true
        onCancel?()
    }
}

// MARK: - WKWebView 包装

/// 极验 fullpage H5：脚本通过 `geetestSuccess` / `geetestError` 两个 message handler 回传。
final class GeetestWKWebView: UIView {
    var onResult: ((String, String) -> Void)?
    var onError: ((String) -> Void)?

    private let scriptHandler = GeetestScriptHandler()
    private let webView: WKWebView

    init(gt: String, challenge: String) {
        let controller = WKUserContentController()
        controller.add(scriptHandler, name: "geetestSuccess")
        controller.add(scriptHandler, name: "geetestError")
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: .zero, configuration: config)

        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        scriptHandler.owner = self

        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        addFilling(webView)
        webView.loadHTMLString(
            Self.html(gt: gt, challenge: challenge),
            baseURL: URL(string: "https://passport.bilibili.com")
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    fileprivate func handle(_ message: WKScriptMessage) {
        switch message.name {
        case "geetestSuccess":
            guard let body = message.body as? [String: Any],
                  let validate = body["geetest_validate"] as? String,
                  let seccode = body["geetest_seccode"] as? String,
                  !validate.isEmpty, !seccode.isEmpty else { return }
            onResult?(validate, seccode)
        case "geetestError":
            onError?("\(message.body)")
        default:
            break
        }
    }

    private static func html(gt: String, challenge: String) -> String {
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let js = """
        var C,S,T,t;
        T=function(){if(C&&S&&!t){t=Geetest(C).onSuccess(function(){R("geetestSuccess",t.getValidate())}).onError(function(o){R("geetestError",o)}).onClose(function(o){R("geetestError",o)});t.onReady(function(){t.verify()})}};
        window.geetest_\(stamp)=function(d){
          if(!d||d.status!="success"){R("geetestError",JSON.stringify(d));return}
          C=Object.assign({gt:"\(gt)",challenge:"\(challenge)",offline:false,new_captcha:true,product:"bind",width:"100%",https:true,protocol:"https://"},d.data);
          T()
        };
        window.G=function(){S=1;T()};
        window.E=function(){document.getElementById("tip").textContent="验证码加载失败，请稍后重试"};
        """
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <style>
          html,body{margin:0;padding:0;background:transparent;font-family:-apple-system,sans-serif}
          #tip{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;color:#909090;font-size:14px}
        </style>
        </head>
        <body>
        <div id="tip">正在加载安全验证…</div>
        <script>
          var R=function(name,payload){try{window.webkit.messageHandlers[name].postMessage(payload)}catch(e){}};
          \(js)
        </script>
        <script src="https://static.geetest.com/static/js/fullpage.0.0.0.js" onload="G()" onerror="E()"></script>
        <script src="https://api.geetest.com/gettype.php?gt=\(gt)&callback=geetest_\(stamp)" onerror="E()"></script>
        </body>
        </html>
        """
    }
}

/// 弱引用转发，避免 `WKUserContentController` 强持有 web view 形成环。
private final class GeetestScriptHandler: NSObject, WKScriptMessageHandler {
    weak var owner: GeetestWKWebView?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.handle(message)
    }
}
