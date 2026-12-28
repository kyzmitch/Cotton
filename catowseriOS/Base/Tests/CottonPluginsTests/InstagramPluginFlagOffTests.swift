import CottonBase
import Foundation
import Testing
import WebKit
@testable import CottonPlugins

@Suite(.serialized)
@MainActor
struct InstagramPluginFlagOffTests {
    private final class TestMessageHandler: NSObject, WKScriptMessageHandler {
        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {}
    }

    @Test func instagramPluginStillEnablesWhenSnifferIsOff() async throws {
        let controller = WKUserContentController()
        let handler = TestMessageHandler()
        try InstagramContentPlugin().accept(
            controller,
            Host(input: "instagram.com"),
            true,
            false,
            handler
        )

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
        webView.loadHTMLString(
            "<html><body>instagram fixture</body></html>",
            baseURL: URL(string: "https://www.instagram.com/")
        )
        try await waitUntilLoaded(webView)

        let cottonType = try await webView.evaluateJavaScript("typeof window.__cotton__") as? String
        #expect(cottonType == "object")

        try await webView.evaluateJavaScript(InstagramContentPlugin().scriptString(true) ?? "")
        let enabled = try await webView.evaluateJavaScript("window.__cotton__.ig.enabled") as? Bool
        #expect(enabled == true)
    }

    private func waitUntilLoaded(_ webView: WKWebView) async throws {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if webView.isLoading == false, webView.url != nil {
                return
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        Issue.record("Timed out waiting for Instagram fixture to load")
    }
}
