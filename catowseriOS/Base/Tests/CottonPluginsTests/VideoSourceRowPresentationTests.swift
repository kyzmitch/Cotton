import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct VideoSourceRowPresentationTests {
    private func source(kind: DetectedVideoSource.Kind, protected: Bool = false) -> DetectedVideoSource {
        DetectedVideoSource(
            url: URL(string: "https://cdn.example/video")!,
            kind: kind,
            title: "Clip",
            pageURL: URL(string: "https://example.com/watch"),
            via: ["dom"],
            isProtected: protected,
            durationSeconds: 125
        )
    }

    @Test func progressiveSourceIsDownloadable() {
        let presentation = source(kind: .progressive).rowPresentation(listIndex: 0)
        #expect(presentation.isDownloadable)
        #expect(presentation.disabledReasonKey == nil)
        #expect(presentation.kindBadge == "txt_kind_mp4")
        #expect(presentation.durationText == "2:05")
    }

    @Test func blobDashAndProtectedAreDisabled() {
        let blob = source(kind: .blob).rowPresentation(listIndex: 0)
        #expect(!blob.isDownloadable)
        #expect(blob.disabledReasonKey == "txt_video_not_downloadable_blob")

        let dash = source(kind: .dash).rowPresentation(listIndex: 0)
        #expect(!dash.isDownloadable)
        #expect(dash.disabledReasonKey == "txt_video_not_downloadable_dash")

        let protected = source(kind: .progressive, protected: true).rowPresentation(listIndex: 0)
        #expect(!protected.isDownloadable)
        #expect(protected.disabledReasonKey == "txt_video_not_downloadable_protected")
    }
}