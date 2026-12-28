import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct VideoBridgeDecodingTests {
    private func envelopeJSON(sources: [[String: Any]], extras: [String: Any] = [:]) throws -> Data {
        var root: [String: Any] = [
            "v": 1,
            "page": ["url": "https://example.com/watch", "title": "Example"],
            "frame": ["url": "https://example.com/watch", "isTop": true],
            "sources": sources
        ]
        for (key, value) in extras {
            root[key] = value
        }
        return try JSONSerialization.data(withJSONObject: root)
    }

    @Test func decodesValidV1Message() throws {
        let data = try envelopeJSON(sources: [[
            "url": "https://cdn.example/v.mp4",
            "kind": "progressive",
            "via": "dom",
            "mime": "video/mp4"
        ]])

        let message = try data.decodeMediaSourcesMessageV1()
        #expect(message.sources.count == 1)
        let source = try #require(message.sources.first)
        #expect(source.url.absoluteString == "https://cdn.example/v.mp4")
        #expect(source.kind == .progressive)
        #expect(source.mimeType == "video/mp4")
        #expect(source.title == "Example")
        #expect(source.pageURL?.absoluteString == "https://example.com/watch")
        #expect(source.via == ["dom"])
    }

    @Test func unsupportedVersionThrows() throws {
        let data = try envelopeJSON(sources: [], extras: ["v": 2])
        #expect(throws: Data.MediaSourcesDecodingError.unsupportedVersion(2)) {
            try data.decodeMediaSourcesMessageV1()
        }
    }

    @Test func partialFailureKeepsValidSources() throws {
        let data = try envelopeJSON(sources: [
            ["url": "https://cdn.example/a.mp4", "kind": "progressive", "via": "dom"],
            ["url": "not a url", "kind": "progressive", "via": "dom"],
            [
                "url": "https://cdn.example/c.mp4",
                "kind": "progressive",
                "via": "network",
                "experimental": true
            ] as [String: Any]
        ])

        let message = try data.decodeMediaSourcesMessageV1()
        #expect(message.sources.count == 2)
        #expect(message.sources.map(\.url.absoluteString) == [
            "https://cdn.example/a.mp4",
            "https://cdn.example/c.mp4"
        ])
    }

    @Test func rejectsDisallowedScheme() throws {
        let source = DetectedVideoSource(
            wireDictionary: [
                "url": "file:///etc/hosts",
                "kind": "progressive",
                "via": "dom"
            ],
            pageTitle: nil,
            pageURL: nil
        )
        #expect(source == nil)
    }

    @Test func allowsBlobMarker() throws {
        let source = DetectedVideoSource(
            wireDictionary: [
                "url": "blob:https://example.com/uuid",
                "kind": "blob",
                "via": "dom"
            ],
            pageTitle: "Page",
            pageURL: URL(string: "https://example.com")
        )
        #expect(source?.kind == .blob)
    }

    @Test func blobURLWithProgressiveKindBecomesNonDownloadableMarker() throws {
        let source = DetectedVideoSource(
            wireDictionary: [
                "url": "blob:https://example.com/uuid",
                "kind": "progressive",
                "via": "dom"
            ],
            pageTitle: "Forged",
            pageURL: URL(string: "https://example.com")
        )
        #expect(source?.kind == .blob)
        #expect(source?.rowPresentation(listIndex: 0).isDownloadable == false)
    }

    @Test func blobURLWithHLSKindBecomesNonDownloadableMarker() throws {
        let source = DetectedVideoSource(
            wireDictionary: [
                "url": "blob:https://example.com/uuid",
                "kind": "hls",
                "via": "network"
            ],
            pageTitle: nil,
            pageURL: nil
        )
        #expect(source?.kind == .blob)
        #expect(source?.rowPresentation(listIndex: 0).isDownloadable == false)
    }

    @Test func sourceWithoutViaStillDecodes() throws {
        let source = DetectedVideoSource(
            wireDictionary: [
                "url": "https://cdn.example/v.mp4",
                "kind": "progressive"
            ],
            pageTitle: nil,
            pageURL: nil
        )
        #expect(source != nil)
        #expect(source?.via.isEmpty == true)
    }

    @Test func viaSplitsOnPlus() throws {
        let source = DetectedVideoSource(
            wireDictionary: [
                "url": "https://cdn.example/v.mp4",
                "kind": "hls",
                "via": "dom+markup"
            ],
            pageTitle: nil,
            pageURL: nil
        )
        #expect(source?.via == ["dom", "markup"])
    }

    @Test func tooManySourcesThrows() throws {
        let sources = (0..<51).map { index in
            [
                "url": "https://cdn.example/\(index).mp4",
                "kind": "progressive",
                "via": "dom"
            ] as [String: Any]
        }
        let data = try envelopeJSON(sources: sources)
        #expect(throws: Data.MediaSourcesDecodingError.tooManySources(51)) {
            try data.decodeMediaSourcesMessageV1()
        }
    }
}
