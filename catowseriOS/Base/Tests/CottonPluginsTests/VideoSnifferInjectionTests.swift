import Foundation
import Testing
@testable import CottonPlugins

@Suite(.serialized)
@MainActor
struct VideoSnifferInjectionTests {
    private let sampleMP4 = URL.cottonTestMedia("sample.mp4")
    private let sampleM3U8 = URL.cottonTestMedia("sample.m3u8")

    @Test("Nested video inside a dynamically added div is reported to native")
    func nestedDynamicallyAddedVideoIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("nested_video")

        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported, "Nested <video> inside an added <div> must reach native via mediaSources")
    }

    @Test func videoSourceChildElementIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("video_source_child")

        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported)
    }

    @Test func javascriptAssignedSrcIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("js_assigned_src")

        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported)
    }

    @Test func fetchHlsManifestIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("fetch_hls_manifest")

        let reported = await harness.waitForSourceURL(sampleM3U8)
        #expect(reported)
    }

    @Test func xhrArrayBufferDoesNotBreakPage() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("xhr_arraybuffer")
        try await Task.sleep(nanoseconds: 300_000_000)

        let hasError = harness.webView.url == nil
        #expect(hasError == false)
    }

    @Test func wrappedFetchStillReportsManifest() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("fetch_wrapped")

        let reported = await harness.waitForSourceURL(sampleM3U8)
        #expect(reported)
    }

    @Test func pushStateSPAUsesUpdatedPageURL() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("pushstate_spa")

        _ = await harness.waitForSourceURL(sampleMP4)
        let messages = harness.messageCaptor.messages(withKey: "mediaSources")
        let pageURLs = messages.compactMap { message -> String? in
            guard let page = message.mediaSourcesEnvelope?["page"] as? [String: Any] else {
                return nil
            }
            return page["url"] as? String
        }
        #expect(pageURLs.contains(where: { $0.contains("episode-2") }))
    }

    @Test func emePageMarksSourcesProtected() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("eme_page")

        let hasEME = try await harness.webView.evaluateJavaScript(
            "typeof navigator.requestMediaKeySystemAccess === 'function'"
        ) as? Bool
        guard hasEME == true else {
            Issue.record("navigator.requestMediaKeySystemAccess is unavailable in this WebKit runtime")
            return
        }

        _ = await harness.waitForSourceURL(sampleMP4, timeout: 2)
        let protectedValues = harness.messageCaptor.messages(withKey: "mediaSources").flatMap { message -> [Bool] in
            guard let sources = message.mediaSourcesEnvelope?["sources"] as? [[String: Any]] else {
                return []
            }
            return sources.compactMap { $0["protected"] as? Bool }
        }
        #expect(protectedValues.contains(true))
    }

    @Test func blobVideoIsReportedAsBlobKind() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("blob_video")

        let deadline = Date().addingTimeInterval(6)
        var foundBlob = false
        while Date() < deadline {
            for message in harness.messageCaptor.messages(withKey: "mediaSources") {
                guard let sources = message.mediaSourcesEnvelope?["sources"] as? [[String: Any]] else {
                    continue
                }
                if sources.contains(where: { ($0["kind"] as? String) == "blob" }) {
                    foundBlob = true
                    break
                }
            }
            if foundBlob {
                break
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        #expect(foundBlob)
    }

    @Test func baseHrefSnapshotIncludesPageContext() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("base_href")

        let htmlMessages = await harness.waitForMessages(withKey: "html", timeout: 4)
        guard let payload = htmlMessages.last?.htmlPayload else {
            Issue.record("Expected html markup snapshot")
            return
        }
        #expect(payload["pageURL"] as? String == "cotton-test://pages/base_href")
        #expect(payload["baseURI"] as? String == "https://site.example/watch/1/")
        #expect((payload["htmlString"] as? String)?.contains("/media/c.mp4") == true)
    }

    @Test func videoInsideOpenShadowRootIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("shadow_initial")

        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported, "Media already inside an open shadow root must be discovered")
    }

    @Test func dynamicallyAddedShadowHostVideoIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("shadow_dynamic")

        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported, "A shadow host added later must have its open shadow media discovered")
    }

    @Test func nestedOpenShadowRootVideoIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("shadow_nested")

        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported, "Media inside a nested open shadow root must be discovered")
    }

    @Test func lateMutationInsideObservedShadowRootIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("shadow_late")

        _ = try await harness.webView.evaluateJavaScript(
            """
            const video = document.createElement('video');
            video.src = '\(sampleMP4)';
            window.__cottonShadow.appendChild(video);
            true;
            """
        )
        let reported = await harness.waitForSourceURL(sampleMP4)
        #expect(reported, "A video added later inside an open shadow root must be discovered")
    }

    @Test func iframePlayerReportsFromChildFrame() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("iframe_player")

        let reported = await harness.waitForSourceURL(sampleMP4, timeout: 4)
        let frameURLs = harness.messageCaptor.messages(withKey: "mediaSources").compactMap { message -> Bool? in
            guard let frame = message.mediaSourcesEnvelope?["frame"] as? [String: Any] else {
                return nil
            }
            return frame["isTop"] as? Bool
        }
        #expect(reported)
        #expect(frameURLs.contains(false))
    }
}
