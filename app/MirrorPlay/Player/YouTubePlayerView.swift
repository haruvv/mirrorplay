import SwiftUI
import WebKit

/// 公式 YouTube IFrame Player を WKWebView で表示するビュー（ダウンロードはしない）
struct YouTubePlayerView {
    let model: PlayerModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        let model: PlayerModel

        init(model: PlayerModel) {
            self.model = model
        }

        func makeWebView() -> WKWebView {
            let config = WKWebViewConfiguration()
            config.mediaTypesRequiringUserActionForPlayback = []
            #if os(iOS)
            config.allowsInlineMediaPlayback = true
            config.allowsPictureInPictureMediaPlayback = true
            #endif
            config.userContentController.add(WeakMessageHandler(self), name: "mp")

            let webView = WKWebView(frame: .zero, configuration: config)
            webView.navigationDelegate = self
            webView.uiDelegate = self
            #if os(iOS)
            webView.isOpaque = false
            webView.backgroundColor = .black
            webView.scrollView.backgroundColor = .black
            webView.scrollView.isScrollEnabled = false
            webView.scrollView.bounces = false
            webView.scrollView.contentInsetAdjustmentBehavior = .never
            #else
            webView.underPageBackgroundColor = .black
            #endif

            model.evaluate = { [weak webView] script in
                webView?.evaluateJavaScript(script, completionHandler: nil)
            }
            webView.loadHTMLString(PlayerHTML.page, baseURL: PlayerHTML.baseURL)
            return webView
        }

        func teardown(_ webView: WKWebView) {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: "mp")
            webView.stopLoading()
        }

        // JS → Swift
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            model.handle(message: message.body)
        }

        // YouTube ロゴ等のクリックで WebView 全体が遷移しないよう、外部ブラウザで開く
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? false
            guard isMainFrame, let url = navigationAction.request.url else { return .allow }
            if url.absoluteString.hasPrefix(PlayerHTML.origin) || url.scheme == "about" {
                return .allow
            }
            openExternally(url)
            return .cancel
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url { openExternally(url) }
            return nil
        }

        private func openExternally(_ url: URL) {
            #if os(iOS)
            UIApplication.shared.open(url)
            #else
            NSWorkspace.shared.open(url)
            #endif
        }
    }
}

#if os(macOS)
extension YouTubePlayerView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView {
        context.coordinator.makeWebView()
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.teardown(nsView)
    }
}
#else
extension YouTubePlayerView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.makeWebView()
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.teardown(uiView)
    }
}
#endif

/// WKUserContentController が handler を強参照するので、循環参照を避けるためのラッパー
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
