import CottonPlugins
import Foundation
import ObjectiveC
import WebKit

/// Loads fixture HTML in a `WKWebView`, injects `__cotton__.js` through `JSPluginFactory`,
/// and captures `cottonHandler` messages.
@MainActor
final class VideoSnifferTestHarness {
    let webView: WKWebView
    let messageCaptor: CottonScriptMessageCaptor

    private static var scriptsRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/CottonPlugins/Scripts")
    }

    init() throws {
        let configuration = WKWebViewConfiguration()
        let handler = CottonTestURLSchemeHandler(scriptsRoot: Self.scriptsRoot)
        configuration.setURLSchemeHandler(handler, forURLScheme: CottonTestURL.scheme)

        let userContentController = WKUserContentController()
        let basePlugin = BasePlugin()
        let script = try JSPluginFactory.shared.script(
            for: basePlugin,
            with: .atDocumentStart,
            isMainFrameOnly: false
        )
        userContentController.addUserScript(script)

        messageCaptor = CottonScriptMessageCaptor()
        userContentController.add(messageCaptor, name: basePlugin.messageHandlerName)
        configuration.userContentController = userContentController

        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
    }

    func loadPage(_ name: String) async throws {
        messageCaptor.reset()
        let url = CottonTestURL.page(name)
        _ = try await webView.loadAndWait(for: url)
    }

    func waitForSourceURL(
        _ url: String,
        timeout: TimeInterval = 3
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if messageCaptor.allReportedSourceURLs().contains(url) {
                return true
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return messageCaptor.allReportedSourceURLs().contains(url)
    }

    func waitForMessages(
        withKey key: String,
        timeout: TimeInterval = 3
    ) async -> [CapturedScriptMessage] {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matches = messageCaptor.messages(withKey: key)
            if !matches.isEmpty {
                return matches
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return messageCaptor.messages(withKey: key)
    }
}

private extension WKWebView {
    func loadAndWait(for url: URL) async throws -> WKNavigation? {
        try await withCheckedThrowingContinuation { continuation in
            class NavigationDelegate: NSObject, WKNavigationDelegate {
                var continuation: CheckedContinuation<WKNavigation?, Error>?
                var didFinish = false

                func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
                    guard !didFinish else { return }
                    didFinish = true
                    continuation?.resume(returning: navigation)
                    continuation = nil
                }

                func webView(
                    _ webView: WKWebView,
                    didFail navigation: WKNavigation!,
                    withError error: Error
                ) {
                    guard !didFinish else { return }
                    didFinish = true
                    continuation?.resume(throwing: error)
                    continuation = nil
                }

                func webView(
                    _ webView: WKWebView,
                    didFailProvisionalNavigation navigation: WKNavigation!,
                    withError error: Error
                ) {
                    guard !didFinish else { return }
                    didFinish = true
                    continuation?.resume(throwing: error)
                    continuation = nil
                }
            }

            let delegate = NavigationDelegate()
            objc_setAssociatedObject(
                self,
                &AssociatedKeys.navigationDelegate,
                delegate,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
            delegate.continuation = continuation
            navigationDelegate = delegate
            load(URLRequest(url: url))
        }
    }
}

private enum AssociatedKeys {
    static var navigationDelegate = "videoSnifferNavigationDelegate"
}