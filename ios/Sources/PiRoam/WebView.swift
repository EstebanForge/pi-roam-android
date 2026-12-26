import SwiftUI
import UIKit
import WebKit

struct WebView: UIViewRepresentable {
    let url: URL
    let serverOrigin: String?
    let embedded: Bool
    let loopbackOrigin: String

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.addUserScript(
            WKUserScript(source: LinkGuard.script, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        config.userContentController.add(context.coordinator, name: "openExternal")
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: url))
        context.coordinator.loaded = url
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loaded != url {
            context.coordinator.loaded = url
            web.load(URLRequest(url: url))
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: WebView
        var loaded: URL?

        init(_ parent: WebView) {
            self.parent = parent
        }

        private func openExternal(_ url: URL) {
            UIApplication.shared.open(url)
        }

        private func loopbackURL(from url: URL) -> URL? {
            var out = parent.loopbackOrigin
            let path = url.path.isEmpty ? "/" : url.path
            out += path
            if let q = url.query { out += "?" + q }
            if let f = url.fragment { out += "#" + f }
            return URL(string: out)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "about" || scheme == "blob" || scheme == "data" {
                decisionHandler(.allow)
                return
            }
            if scheme == "mailto" {
                openExternal(url)
                decisionHandler(.cancel)
                return
            }
            guard scheme == "http" || scheme == "https" else {
                decisionHandler(.cancel)
                return
            }
            let target = originOf(url)
            if target == parent.loopbackOrigin {
                decisionHandler(.allow)
                return
            }
            if parent.embedded, let server = parent.serverOrigin, target == server {
                if let local = loopbackURL(from: url) {
                    webView.load(URLRequest(url: local))
                }
                decisionHandler(.cancel)
                return
            }
            openExternal(url)
            decisionHandler(.cancel)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                let scheme = url.scheme?.lowercased() ?? ""
                if scheme == "http" || scheme == "https" || scheme == "mailto" {
                    openExternal(url)
                }
            }
            return nil
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "openExternal", let raw = message.body as? String, let url = URL(string: raw) else {
                return
            }
            openExternal(url)
        }
    }
}
