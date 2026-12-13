import CottonBase
import Foundation
import Testing
import WebKit
@testable import CottonPlugins

@Suite(.serialized)
@MainActor
struct JavaScriptPluginVisitorTests {
    private final class TestMessageHandler: NSObject, WKScriptMessageHandler {
        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {}
    }

  @Test func basePluginUsesDocumentStartAndAllFrames() throws {
        let controller = WKUserContentController()
        let handler = TestMessageHandler()
        try BasePlugin().accept(
            controller,
            Host(input: "example.com"),
            true,
            true,
            handler
        )

        let script = try #require(controller.userScripts.only)
        #expect(script.injectionTime == .atDocumentStart)
        #expect(script.isForMainFrameOnly == false)
    }

    @Test func instagramPluginUsesDocumentStartAndMainFrameOnly() throws {
        let controller = WKUserContentController()
        let handler = TestMessageHandler()
        try InstagramContentPlugin().accept(
            controller,
            Host(input: "instagram.com"),
            true,
            true,
            handler
        )

        let script = try #require(controller.userScripts.only)
        #expect(script.injectionTime == .atDocumentStart)
        #expect(script.isForMainFrameOnly == true)
    }

    @Test func basePluginSkippedWhenSnifferFeatureIsOff() throws {
        let controller = WKUserContentController()
        let handler = TestMessageHandler()
        let canVisit = try controller.canVisit(
            BasePlugin(),
            Host(input: "example.com"),
            true,
            false,
            handler
        )
        #expect(canVisit == false)
        #expect(controller.userScripts.isEmpty)
    }
}

private extension Array where Element == WKUserScript {
    var only: WKUserScript? {
        count == 1 ? self[0] : nil
    }
}