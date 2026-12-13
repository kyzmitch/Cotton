import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct DetectedSourcesStoreTests {
    private func source(
        _ url: String,
        via: [String] = ["dom"],
        title: String? = "Page"
    ) -> DetectedVideoSource {
        DetectedVideoSource(
            url: URL(string: url)!,
            kind: .progressive,
            title: title,
            pageURL: URL(string: "https://example.com/watch"),
            via: via
        )
    }

    @Test func mergeUnionsViaForSameURL() {
        let store = DetectedSourcesStore()
        _ = store.merge([source("https://cdn.example/a.mp4", via: ["dom"])])
        let merged = store.merge([source("https://cdn.example/a.mp4", via: ["markup"])])

        #expect(merged.count == 1)
        #expect(merged[0].via.sorted() == ["dom", "markup"])
    }

    @Test func resetClearsSources() {
        let store = DetectedSourcesStore()
        _ = store.merge([source("https://cdn.example/a.mp4")])
        store.reset()
        #expect(store.isEmpty)
    }

    @Test func capDropsAdditionalURLs() {
        let store = DetectedSourcesStore()
        var batch: [DetectedVideoSource] = []
        for index in 0..<VideoBridgeLimits.maxSourcesPerDocument + 1 {
            batch.append(source("https://cdn.example/\(index).mp4"))
        }
        let merged = store.merge(batch)
        #expect(merged.count == VideoBridgeLimits.maxSourcesPerDocument)
    }
}