import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct DetectedSourcesStoreTests {
    private func source(
        _ url: String,
        via: [String] = ["dom"],
        title: String? = "Page",
        pageURL: URL? = URL(string: "https://example.com/watch")
    ) throws -> DetectedVideoSource {
        DetectedVideoSource(
            url: try #require(URL(string: url)),
            kind: .progressive,
            title: title,
            pageURL: pageURL,
            via: via
        )
    }

    @Test func mergeUnionsViaForSameURL() throws {
        let store = DetectedSourcesStore()
        _ = store.merge([try source("https://cdn.example/a.mp4", via: ["dom"])])
        let merged = store.merge([try source("https://cdn.example/a.mp4", via: ["markup"])])

        #expect(merged.count == 1)
        #expect(merged[0].via.sorted() == ["dom", "markup"])
    }

    @Test func resetClearsSources() throws {
        let store = DetectedSourcesStore()
        _ = store.merge([try source("https://cdn.example/a.mp4")])
        store.reset()
        #expect(store.isEmpty)
    }

    @Test func capDropsAdditionalURLs() throws {
        let store = DetectedSourcesStore()
        var batch: [DetectedVideoSource] = []
        for index in 0..<DetectedSourcesStore.maxSourcesPerDocument + 1 {
            batch.append(try source("https://cdn.example/\(index).mp4"))
        }
        let merged = store.merge(batch)
        #expect(merged.count == DetectedSourcesStore.maxSourcesPerDocument)
    }

    @Test func ingestSeparatesDeniedAndAllowedSources() throws {
        let store = DetectedSourcesStore()
        let allowed = try source(
            "https://news.example/a.mp4",
            title: "Article",
            pageURL: URL(string: "https://news.example/article")
        )
        let denied = DetectedVideoSource(
            url: try #require(URL(string: "https://rr1---sn-ab5szn7s.googlevideo.com/videoplayback")),
            kind: .progressive,
            pageURL: URL(string: "https://news.example/article"),
            via: ["dom"]
        )

        _ = store.ingest([allowed], frameURL: URL(string: "https://news.example/article"))
        let snapshot = store.ingest(
            [denied],
            frameURL: URL(string: "https://www.youtube-nocookie.com/embed/abc")
        )

        #expect(snapshot.allowedSources.count == 1)
        #expect(snapshot.allowedSources[0].url == allowed.url)
        #expect(snapshot.deniedServiceNames == ["YouTube"])
    }

    @Test func resetClearsDeniedServiceNames() throws {
        let store = DetectedSourcesStore()
        let denied = DetectedVideoSource(
            url: try #require(URL(string: "https://www.youtube.com/watch?v=abc")),
            kind: .progressive,
            pageURL: URL(string: "https://www.youtube.com/watch?v=abc"),
            via: ["dom"]
        )
        _ = store.ingest([denied], frameURL: nil)
        store.reset()
        #expect(store.snapshot().deniedServiceNames.isEmpty)
    }
}
