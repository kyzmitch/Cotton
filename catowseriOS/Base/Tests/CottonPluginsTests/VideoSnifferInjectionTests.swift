import Foundation
import Testing
@testable import CottonPlugins

/// Proves current `__cotton__.js` detection defects before the sniffer rewrite lands.
@Suite(.serialized)
@MainActor
struct VideoSnifferInjectionTests {
    @Test("Nested video inside a dynamically added div is reported to native")
    func nestedDynamicallyAddedVideoIsReported() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("nested_video")

        // Allow MutationObserver callbacks to run.
        try await Task.sleep(nanoseconds: 500_000_000)

        let mediaSampleURL = CottonTestURL.media("sample.mp4")
        let domVideoMessages = harness.messageCaptor.messages(containing: "domVideos")

        let reportedNestedVideo = domVideoMessages.contains { message in
            message.bodyDescription.contains(mediaSampleURL)
        }

        #expect(
            reportedNestedVideo,
            "Defects #1/#2: nested <video> inside an added <div> must reach native via cottonHandler"
        )
    }

    @Test func harnessLoadsFixturePageWithoutError() async throws {
        let harness = try VideoSnifferTestHarness()
        try await harness.loadPage("video_source_child")
    }
}