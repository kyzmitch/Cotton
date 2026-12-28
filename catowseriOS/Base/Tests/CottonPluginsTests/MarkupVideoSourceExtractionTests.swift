import Foundation
import SwiftSoup
import Testing
@testable import CottonPlugins

@Suite
struct MarkupVideoSourceExtractionTests {
    private let baseURI = "https://site.example/watch/1"
    private let pageURL = URL(string: "https://site.example/watch/1")

    private func parse(_ html: String) throws -> Document {
        try SwiftSoup.parse(html, baseURI)
    }

    private func sourceURL(from html: String) throws -> String? {
        let document = try parse(html)
        let element = try #require(document.select("video, audio").first())
        return element.detectedVideoSource(pageTitle: "Example", pageURL: pageURL)?.url.absoluteString
    }

    @Test func absoluteSrcOnVideo() throws {
        #expect(try sourceURL(from: #"<video src="https://cdn.example/a.mp4"></video>"#) == "https://cdn.example/a.mp4")
    }

    @Test func sourceChildElement() throws {
        let html = #"<video controls><source src="https://cdn.example/b.mp4" type="video/mp4"></video>"#
        #expect(try sourceURL(from: html) == "https://cdn.example/b.mp4")
    }

    @Test func rootRelativeSrc() throws {
        #expect(try sourceURL(from: #"<video src="/media/c.mp4"></video>"#) == "https://site.example/media/c.mp4")
    }

    @Test func pathRelativeSrc() throws {
        #expect(try sourceURL(from: #"<video src="d.mp4"></video>"#) == "https://site.example/watch/d.mp4")
    }

    @Test func protocolRelativeSource() throws {
        let html = #"<video><source src="//cdn.example/e.mp4"></video>"#
        #expect(try sourceURL(from: html) == "https://cdn.example/e.mp4")
    }

    @Test func baseHrefIsHonored() throws {
        let html = #"<base href="https://static.example/v/"><video src="d.mp4"></video>"#
        let document = try parse(html)
        let messageData = try JSONSerialization.data(withJSONObject: [
            "v": 1,
            "pageURL": "https://site.example/watch/1",
            "baseURI": "https://static.example/v/",
            "title": "Example",
            "htmlString": html
        ])
        let message = try JSONDecoder().decode(HTMLContentMessage.self, from: messageData)
        let url = try #require(message.detectedVideoSourcesFromMarkup().first?.url.absoluteString)
        #expect(url == "https://static.example/v/d.mp4")
        _ = document
    }

    @Test func prefersIOSPlayableSourceAmongAlternatives() throws {
        let html = """
        <video>
          <source src="a.webm" type="video/webm">
          <source src="a.mp4" type="video/mp4">
        </video>
        """
        #expect(try sourceURL(from: html) == "https://site.example/watch/a.mp4")
    }

    @Test func progressiveMP4WithMpdInPathSuffixMustNotBecomeDASH() throws {
        let document = try parse(#"<video src="https://cdn.example/movie.mpd.mp4"></video>"#)
        let element = try #require(document.select("video").first())
        let source = try #require(element.detectedVideoSource(pageTitle: nil, pageURL: pageURL))
        #expect(source.kind == .progressive)
    }

    @Test func progressiveMP4WithM3U8InQueryMustNotBecomeHLS() throws {
        let document = try parse(#"<video src="https://cdn.example/clip.mp4?fallback=master.m3u8"></video>"#)
        let element = try #require(document.select("video").first())
        let source = try #require(element.detectedVideoSource(pageTitle: nil, pageURL: pageURL))
        #expect(source.kind == .progressive)
    }

    @Test func pathExtensionStillDetectsHLSAndDASH() throws {
        let hlsDocument = try parse(#"<video src="https://cdn.example/master.m3u8"></video>"#)
        let hls = try #require(hlsDocument.select("video").first()?.detectedVideoSource(pageTitle: nil, pageURL: pageURL))
        #expect(hls.kind == .hls)

        let dashDocument = try parse(#"<video src="https://cdn.example/manifest.mpd"></video>"#)
        let dash = try #require(dashDocument.select("video").first()?.detectedVideoSource(pageTitle: nil, pageURL: pageURL))
        #expect(dash.kind == .dash)
    }

    @Test func blobMarkerIsKept() throws {
        let html = #"<video src="blob:https://site.example/1b2c"></video>"#
        let document = try parse(html)
        let element = try #require(document.select("video").first())
        let source = try #require(element.detectedVideoSource(pageTitle: nil, pageURL: pageURL))
        #expect(source.kind == .blob)
    }

    @Test func dataSrcWithoutSrcProducesNothing() throws {
        #expect(try sourceURL(from: #"<video data-src="https://cdn.example/hidden.mp4"></video>"#) == nil)
    }

    @Test func upperCaseMarkupWorks() throws {
        #expect(try sourceURL(from: #"<VIDEO SRC="https://cdn.example/up.mp4"></VIDEO>"#) == "https://cdn.example/up.mp4")
    }

    @Test func swiftSoupAttrReturnsEmptyForMissingAttribute() throws {
        let document = try parse(#"<video></video>"#)
        let video = try #require(document.select("video").first())
        #expect((try? video.hasAttr("src")) == false)
        #expect((try? video.attr("src")) == "")
    }
}
