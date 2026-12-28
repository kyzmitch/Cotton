import Foundation
import Testing
@testable import CottonNetworking

private func testURL(_ string: String, file: StaticString = #file, line: UInt = #line) -> URL {
  guard let url = URL(string: string) else {
    fatalError("Invalid test URL: \(string)", file: file, line: line)
  }
  return url
}

@Suite
struct ConfiguredDownloadFileNamingTests {
  private struct StubDownload: Downloadable {
    let url: URL
    var hostname: String { "host" }
    var fileDescription: String { "desc" }
    var fileName: String { "clip_stem" }
  }

  @Test func fileNameAddsHeightSuffix() {
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: nil
    )
    let configured = ConfiguredDownload(base: StubDownload(url: testURL("https://cdn/x.m3u8")), chosenVideoQuality: quality)
    #expect(configured.fileName == "clip_stem_720p")
    #expect(quality.fileNameSuffix == "_720p")
  }

  @Test func fileNameUsesKbpsWhenNoResolution() {
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 128_000,
      averageBitRate: nil,
      resolution: nil,
      frameRate: nil,
      codecs: nil,
      estimatedBytes: nil
    )
    #expect(quality.fileNameSuffix == "_128k")
  }

  @Test func fileAtDestinationMatchesAnyQualityDirectory() throws {
    let base = StubDownload(url: testURL("https://cdn/x.m3u8"))
    let downloaded720 = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: nil
    )
    let downloaded = ConfiguredDownload(base: base, chosenVideoQuality: downloaded720)
    let onDiskURL = try downloaded.finalDownloadLocation()
    try? FileManager.default.removeItem(at: onDiskURL)
    try FileManager.default.createDirectory(at: onDiskURL, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: onDiskURL) }
    var isDirectory: ObjCBool = false
    #expect(FileManager.default.fileExists(atPath: onDiskURL.path, isDirectory: &isDirectory))
    #expect(isDirectory.boolValue)
    #expect(downloaded.existingFinalDownloadLocation()?.lastPathComponent == "clip_stem_720p")
    #expect(
      base.fileName.existingFinalLocationMatchingQualityVariants(fileExtension: nil)?
        .lastPathComponent == "clip_stem_720p"
    )

    let lookup1080 = VideoQualityOption(
      id: "hls-variant-1",
      variantIndex: 1,
      peakBitRate: 5_000_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1920, height: 1080),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: nil
    )
    let lookup = ConfiguredDownload(base: base, chosenVideoQuality: lookup1080)
    #expect(lookup.fileName == "clip_stem_1080p")
    #expect(lookup.fileAtDestination()?.lastPathComponent == "clip_stem_720p")
  }

  @Test func existingDownloadedMediaFileFindsExtensionedStem() throws {
    struct StemDownload: Downloadable {
      let url: URL
      var hostname: String { "example.com" }
      var fileDescription: String { "Clip" }
    }
    let file = StemDownload(url: testURL("https://cdn.example/video"))
    let documents = try FileManager.default.documentsDirectoryForDownloads()
    let safeName = file.fileName.replacingOccurrences(of: " ", with: "_")
    let mp4 = documents.appendingPathComponent("\(safeName).mp4")
    try? FileManager.default.removeItem(at: mp4)
    try Data("fake".utf8).write(to: mp4)
    defer { try? FileManager.default.removeItem(at: mp4) }

    #expect(file.fileAtDestination() == nil)
    #expect(file.existingDownloadedMediaFile(matchingExtensions: ["webm", "mp4"])?.lastPathComponent == mp4.lastPathComponent)
  }

  @Test func fileAtDestinationMatchesAnyQualitySuffix() throws {
    struct StemDownload: Downloadable {
      let url: URL
      var hostname: String { "example.com" }
      var fileDescription: String { "Clip540" }
      var fileExtension: String? { "mp4" }
    }
    let file = StemDownload(url: testURL("https://cdn.example/clip.m3u8"))
    let documents = try FileManager.default.documentsDirectoryForDownloads()
    let safeName = file.fileName.replacingOccurrences(of: " ", with: "_")
    let downloaded = documents.appendingPathComponent("\(safeName)_540p.mp4")
    try? FileManager.default.removeItem(at: downloaded)
    try Data("fake".utf8).write(to: downloaded)
    defer { try? FileManager.default.removeItem(at: downloaded) }

    #expect(file.fileName.existingFinalLocationMatchingQualityVariants(fileExtension: "mp4")?.lastPathComponent == downloaded.lastPathComponent)
  }

  @Test func qualityFileNameMatcherAcceptsHeightAndKbpsSuffixes() {
    #expect(HLSQualityVariantFileName("clip_stem_720p").matches(stem: "clip_stem"))
    #expect(HLSQualityVariantFileName("clip_stem_128k").matches(stem: "clip_stem"))
    #expect(!HLSQualityVariantFileName("clip_stem_extra").matches(stem: "clip_stem"))
  }
}
