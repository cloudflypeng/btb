import UIKit
import WebKit

/// 专栏正文（`MobileArticleWebView` 的 UIKit 版）：WKWebView 加载
/// `ArticleHTMLBuilder` 生成的 HTML；禁用 JS，点链接走系统浏览器。
final class ArticleWebView: UIView, WKNavigationDelegate {
    private let webView: WKWebView
    private let onOpenExternal: (URL) -> Void
    private var loadedHTML: String?

    init(onOpenExternal: @escaping (URL) -> Void) {
        self.onOpenExternal = onOpenExternal
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let web = WKWebView(frame: .zero, configuration: configuration)
        self.webView = web
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        addFilling(web)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func load(html: String) {
        guard loadedHTML != html else { return }
        loadedHTML = html
        webView.loadHTMLString(html, baseURL: URL(string: "https://www.bilibili.com"))
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url {
            onOpenExternal(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
