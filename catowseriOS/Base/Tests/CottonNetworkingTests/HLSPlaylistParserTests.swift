import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct HLSPlaylistParserTests {
  private let base = URL(string: "https://cdn.example/hls/master.m3u8") ?? URL(fileURLWithPath: "/")

  @Test func parsesMasterPlaylistIntoQualityOptions() throws {
    let text = try fixtureText("bipbop-fmp4-master.m3u8")
    let parsed = HLSParsedPlaylist.parse(text, baseURL: URL(string: "https://cdn.example/master.m3u8") ?? URL(fileURLWithPath: "/"))
    guard case .master(let master) = parsed else {
      Issue.record("expected master playlist")
      return
    }
    #expect(!master.variants.isEmpty)
    #expect(master.audioRenditions.contains { $0.groupID == "aud1" && $0.uri != nil })
    let options = master.videoQualityOptions(durationSeconds: 600)
    #expect(!options.isEmpty)
    #expect(options.contains { $0.resolution?.height == 720 })
    #expect(options.allSatisfy { $0.codecs.isAssemblableHLSCodecList })
    #expect(!options.contains { ($0.codecs ?? "").lowercased().contains("ac-3") })
  }

  @Test func parsesMediaPlaylistSegmentsAndEndList() {
    let text = """
      #EXTM3U
      #EXT-X-TARGETDURATION:6
      #EXT-X-MEDIA-SEQUENCE:7
      #EXTINF:6.0,
      seg0.ts
      #EXTINF:5.5,
      seg1.ts
      #EXT-X-ENDLIST
      """
    let parsed = HLSParsedPlaylist.parse(text, baseURL: base)
    guard case .media(let media) = parsed else {
      Issue.record("expected media playlist")
      return
    }
    #expect(media.hasEndList)
    #expect(media.mediaSequence == 7)
    #expect(media.segments.count == 2)
    #expect(media.segments[0].mediaSequence == 7)
    #expect(media.segments[1].uri.absoluteString.hasSuffix("seg1.ts"))
    #expect(media.map == nil)
  }

  @Test func parsesByteRangeAndMap() throws {
    let text = try fixtureText("bipbop-fmp4-v2.m3u8")
    let parsed = HLSParsedPlaylist.parse(
      text,
      baseURL: URL(string: "https://cdn.example/v2/prog_index.m3u8") ?? URL(fileURLWithPath: "/")
    )
    guard case .media(let media) = parsed else {
      Issue.record("expected media playlist")
      return
    }
    #expect(media.map?.byteRange == HLSByteRange(length: 719, offset: 0))
    #expect(media.segments.first?.byteRange == HLSByteRange(length: 274201, offset: 719))
    #expect(media.isFMP4)
  }

  @Test func parsesAES128KeyAndIV() {
    let text = """
      #EXTM3U
      #EXT-X-MEDIA-SEQUENCE:3
      #EXT-X-KEY:METHOD=AES-128,URI="https://cdn.example/key.bin",IV=0x00000000000000000000000000000009
      #EXTINF:4.0,
      seg0.ts
      #EXT-X-ENDLIST
      """
    let parsed = HLSParsedPlaylist.parse(text, baseURL: base)
    guard case .media(let media) = parsed else {
      Issue.record("expected media playlist")
      return
    }
    let key = media.segments.first?.key
    #expect(key?.method == .aes128)
    #expect(key?.uri?.absoluteString == "https://cdn.example/key.bin")
    #expect(key?.iv?.count == 16)
    #expect(key?.iv?.last == 9)
  }

  @Test func dropsUnsupportedCodecsFromPicker() {
    let text = """
      #EXTM3U
      #EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=1280x720,CODECS="avc1.4d401f,mp4a.40.2"
      high.m3u8
      #EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=1920x1080,CODECS="hvc1.1.6.L93.B0,mp4a.40.2"
      hevc.m3u8
      """
    let parsed = HLSParsedPlaylist.parse(text, baseURL: base)
    guard case .master(let master) = parsed else {
      Issue.record("expected master playlist")
      return
    }
    let options = master.videoQualityOptions(durationSeconds: 10)
    #expect(options.count == 1)
    #expect(options.first?.resolution?.height == 720)
  }
}

@Suite
struct HLSManualRefusalTests {
  @Test func refusesLiveMediaPlaylist() {
    let text = """
      #EXTM3U
      #EXTINF:4.0,
      seg0.ts
      """
    let parsed = HLSParsedPlaylist.parse(text, baseURL: URL(string: "https://cdn.example/live.m3u8") ?? URL(fileURLWithPath: "/"))
    #expect(
      parsed.manualDownloadRefusal(
        playlistText: text,
        sourceMarkedProtected: false
      )
        == .livePlaylist
    )
  }

  @Test func masterWithoutEndListIsNotLive() {
    let text = """
      #EXTM3U
      #EXT-X-STREAM-INF:BANDWIDTH=1000,CODECS="avc1.4d401f,mp4a.40.2"
      v.m3u8
      """
    let parsed = HLSParsedPlaylist.parse(text, baseURL: URL(string: "https://cdn.example/master.m3u8") ?? URL(fileURLWithPath: "/"))
    #expect(
      parsed.manualDownloadRefusal(
        playlistText: text,
        sourceMarkedProtected: false
      ) == nil
    )
  }

  @Test func refusesSampleAESFairPlayAndProtectedFlag() {
    let sample = "#EXTM3U\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"https://k\"\n#EXT-X-ENDLIST\n"
    let parsedSample = HLSParsedPlaylist.parse(sample, baseURL: URL(string: "https://cdn.example/a.m3u8") ?? URL(fileURLWithPath: "/"))
    #expect(
      parsedSample.manualDownloadRefusal(
        playlistText: sample,
        sourceMarkedProtected: false
      )
        == .sampleAES
    )

    let fairPlay = "#EXTM3U\n#EXT-X-KEY:URI=\"skd://fairplay\"\n#EXT-X-ENDLIST\n"
    let parsedFairPlay = HLSParsedPlaylist.parse(
      fairPlay,
      baseURL: URL(string: "https://cdn.example/a.m3u8") ?? URL(fileURLWithPath: "/")
    )
    #expect(
      parsedFairPlay.manualDownloadRefusal(
        playlistText: fairPlay,
        sourceMarkedProtected: false
      
      ) == .fairPlayKey
    )

    let vod = "#EXTM3U\n#EXT-X-ENDLIST\n"
    let parsedVOD = HLSParsedPlaylist.parse(vod, baseURL: URL(string: "https://cdn.example/a.m3u8") ?? URL(fileURLWithPath: "/"))
    #expect(
      parsedVOD.manualDownloadRefusal(
        playlistText: vod,
        sourceMarkedProtected: true
      )
        == .sourceMarkedProtected
    )
  }
}

func fixtureURL(_ name: String) -> URL {
  let parts = name.split(separator: ".")
  let resource = parts.dropLast().joined(separator: ".")
  let ext = String(parts.last ?? "")
  let bundles = [Bundle.module]
  for bundle in bundles {
    if let url = bundle.url(forResource: resource, withExtension: ext, subdirectory: "Fixtures")
      ?? bundle.url(forResource: resource, withExtension: ext) {
      return url
    }
  }
  fatalError("missing fixture \(name)")
}

func fixtureText(_ name: String) throws -> String {
  try String(contentsOf: fixtureURL(name), encoding: .utf8)
}

func fixtureData(_ name: String) throws -> Data {
  try Data(contentsOf: fixtureURL(name))
}
