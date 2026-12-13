import Testing
@testable import CottonNetworking

@Suite
struct HLSPlaylistTextScannerTests {
  private let vodPlaylist = """
    #EXTM3U
    #EXT-X-VERSION:3
    #EXT-X-TARGETDURATION:10
    #EXTINF:10.0,
    seg0.ts
    #EXT-X-ENDLIST
    """

  @Test func refusesLivePlaylistWithoutEndList() {
    let live = """
      #EXTM3U
      #EXT-X-TARGETDURATION:4
      #EXTINF:4.0,
      seg0.ts
      """
    #expect(HLSPlaylistTextScanner.scan(live) == .livePlaylist)
  }

  @Test func acceptsVodWithEndList() {
    #expect(HLSPlaylistTextScanner.scan(vodPlaylist) == nil)
  }

  @Test func refusesSampleAES() {
    let playlist = vodPlaylist + "\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"https://example/key\""
    #expect(HLSPlaylistTextScanner.scan(playlist) == .sampleAES)
  }

  @Test func refusesFairPlaySkdURI() {
    let playlist = "#EXTM3U\n#EXT-X-KEY:URI=\"skd://fairplay\"\n#EXT-X-ENDLIST\n"
    #expect(HLSPlaylistTextScanner.scan(playlist) == .fairPlayKey)
  }
}
