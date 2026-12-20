import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct VideoSourceRowPresentationTests {
    private func source(kind: DetectedVideoSource.Kind, protected: Bool = false) throws -> DetectedVideoSource {
        DetectedVideoSource(
            url: try #require(URL(string: "https://cdn.example/video")),
            kind: kind,
            title: "Clip",
            pageURL: URL(string: "https://example.com/watch"),
            via: ["dom"],
            isProtected: protected,
            durationSeconds: 125
        )
    }

    @Test func progressiveSourceIsDownloadable() throws {
        let presentation = try source(kind: .progressive).rowPresentation(listIndex: 0)
        #expect(presentation.isDownloadable)
        #expect(presentation.disabledReasonKey == nil)
        #expect(presentation.kindBadge == "txt_kind_mp4")
        #expect(presentation.durationText == "2:05")
    }

    @Test func hlsRowFollowsInAppPlaybackSetting() throws {
        let hlsOn = try source(kind: .hls).rowPresentation(listIndex: 0, allowHLSInAppPlayback: true)
        #expect(hlsOn.isDownloadable)
        #expect(hlsOn.inAppOnlyLabelKey == "txt_plays_in_cotton_only")

        let hlsOff = try source(kind: .hls).rowPresentation(listIndex: 0, allowHLSInAppPlayback: false)
        #expect(!hlsOff.isDownloadable)
        #expect(hlsOff.disabledReasonKey == "txt_hls_row_disabled_in_app_off")

        let mp4 = try source(kind: .progressive).rowPresentation(listIndex: 0, allowHLSInAppPlayback: false)
        #expect(mp4.isDownloadable)
    }

    @Test func blobDashAndProtectedAreDisabled() throws {
        let blob = try source(kind: .blob).rowPresentation(listIndex: 0)
        #expect(!blob.isDownloadable)
        #expect(blob.disabledReasonKey == "txt_video_not_downloadable_blob")

        let forgedBlobURL = DetectedVideoSource(
            url: try #require(URL(string: "blob:https://example.com/uuid")),
            kind: .progressive,
            title: "Clip",
            pageURL: URL(string: "https://example.com/watch"),
            via: ["dom"]
        )
        let forged = forgedBlobURL.rowPresentation(listIndex: 0)
        #expect(!forged.isDownloadable)
        #expect(forged.disabledReasonKey == "txt_video_not_downloadable_blob")

        let dash = try source(kind: .dash).rowPresentation(listIndex: 0)
        #expect(!dash.isDownloadable)
        #expect(dash.disabledReasonKey == "txt_video_not_downloadable_dash")

        let protected = try source(kind: .progressive, protected: true).rowPresentation(listIndex: 0)
        #expect(!protected.isDownloadable)
        #expect(protected.disabledReasonKey == "txt_video_not_downloadable_protected")
    }
}
