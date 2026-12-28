import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct VideoDownloadDenyListTests {
    @Test func youtubeHostMatches() {
        #expect("youtube.com".deniedVideoDownloadServiceName() == "YouTube")
        #expect("www.youtube.com".deniedVideoDownloadServiceName() == "YouTube")
        #expect("m.youtube.com".deniedVideoDownloadServiceName() == "YouTube")
    }

    @Test func youtuBeMatches() {
        #expect("youtu.be".deniedVideoDownloadServiceName() == "YouTube")
    }

    @Test func googlevideoSubdomainMatches() {
        #expect("rr1---sn-ab5szn7s.googlevideo.com".deniedVideoDownloadServiceName() == "YouTube")
    }

    @Test func appleMusicMatches() {
        #expect("music.apple.com".deniedVideoDownloadServiceName() == "Apple Music")
    }

    @Test func allowedHostReturnsNil() {
        #expect("news.example".deniedVideoDownloadServiceName() == nil)
        #expect("cdn.example.com".deniedVideoDownloadServiceName() == nil)
    }

    @Test func embeddedPlayerDeniedThroughFrameAndSourceHosts() throws {
        let pageURL = try #require(URL(string: "https://news.example/article"))
        let frameURL = try #require(URL(string: "https://www.youtube-nocookie.com/embed/abc"))
        let sourceURL = try #require(URL(string: "https://rr1---sn-ab5szn7s.googlevideo.com/videoplayback?id=abc"))
        #expect(
            URL.deniedVideoDownloadServiceName(
                pageURL: pageURL,
                frameURL: frameURL,
                sourceURL: sourceURL
            ) == "YouTube"
        )
    }

    @Test func allowedPageWithAllowedSourceReturnsNil() throws {
        let pageURL = try #require(URL(string: "https://news.example/article"))
        let sourceURL = try #require(URL(string: "https://news.example/a.mp4"))
        #expect(
            URL.deniedVideoDownloadServiceName(
                pageURL: pageURL,
                frameURL: pageURL,
                sourceURL: sourceURL
            ) == nil
        )
    }
}