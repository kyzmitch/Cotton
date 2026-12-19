import Foundation
import Testing
@testable import CottonPlugins

@Suite
struct VideoDownloadDenyListTests {
    @Test func youtubeHostMatches() {
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "youtube.com") == "YouTube")
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "www.youtube.com") == "YouTube")
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "m.youtube.com") == "YouTube")
    }

    @Test func youtuBeMatches() {
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "youtu.be") == "YouTube")
    }

    @Test func googlevideoSubdomainMatches() {
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "rr1---sn-ab5szn7s.googlevideo.com") == "YouTube")
    }

    @Test func appleMusicMatches() {
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "music.apple.com") == "Apple Music")
    }

    @Test func allowedHostReturnsNil() {
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "news.example") == nil)
        #expect(VideoDownloadDenyList.deniedDisplayName(forHost: "cdn.example.com") == nil)
    }

    @Test func embeddedPlayerDeniedThroughFrameAndSourceHosts() throws {
        let pageURL = try #require(URL(string: "https://news.example/article"))
        let frameURL = try #require(URL(string: "https://www.youtube-nocookie.com/embed/abc"))
        let sourceURL = try #require(URL(string: "https://rr1---sn-ab5szn7s.googlevideo.com/videoplayback?id=abc"))
        #expect(
            VideoDownloadDenyList.deniedServiceName(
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
            VideoDownloadDenyList.deniedServiceName(
                pageURL: pageURL,
                frameURL: pageURL,
                sourceURL: sourceURL
            ) == nil
        )
    }
}