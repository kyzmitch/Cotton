import CoreBrowser
import CottonNetworking
import CottonPlugins
import Foundation
import Testing
@testable import CottonUseCases

private func testURL(_ string: String, file: StaticString = #file, line: UInt = #line) -> URL {
  guard let url = URL(string: string) else {
    fatalError("Invalid test URL: \(string)", file: file, line: line)
  }
  return url
}

@Suite
struct DownloadVideoSourceUseCaseTests {
  private struct FixedDiskSpace: DiskSpaceProviding {
    var capacity: AvailableDiskSpace = .known(10_000_000_000)
    func availableCapacityBytes() -> AvailableDiskSpace { capacity }
  }

  private func source(kind: DetectedVideoSource.Kind) -> DetectedVideoSource {
    DetectedVideoSource(
      url: testURL("https://cdn.example/a.mp4"),
      kind: kind,
      pageURL: URL(string: "https://example.com/watch"),
      via: ["dom"]
    )
  }

  @Test func progressiveUsesPeakSize() {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace())
    )
    #expect(useCase.peakDiskUse(for: source(kind: .progressive), probedSizeBytes: 500) == 500)
  }

  @Test func dashIsUnsupported() {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace())
    )
    let configured = ConfiguredDownload(base: source(kind: .dash))
    #expect(throws: DownloadError.self) {
      _ = try useCase.startDownload(
        source: source(kind: .dash),
        configured: configured,
        probedSizeBytes: nil,
        session: FailingDownloadSession()
      )
    }
  }

  @Test func hlsPeakDiskUseNeedsChosenQualityEstimate() {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace())
    )
    let hlsSource = DetectedVideoSource(
      url: testURL("https://cdn.example/vod.m3u8"),
      kind: .hls,
      pageURL: URL(string: "https://example.com/watch"),
      via: ["dom"],
      durationSeconds: 600
    )
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: 2_000_000,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: 187_500_000
    )
    let configured = ConfiguredDownload(base: hlsSource, chosenVideoQuality: quality)
    #expect(
      useCase.peakDiskUse(for: hlsSource, configured: configured, probedSizeBytes: 99_999) == 187_500_000
    )
    #expect(useCase.peakDiskUse(for: hlsSource, probedSizeBytes: 99_999) == nil)
  }

  @Test func builtInEngineUsesOwnPeakFactor() {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace()),
      hlsEngine: { .builtIn }
    )
    let hlsSource = DetectedVideoSource(
      url: testURL("https://cdn.example/vod.m3u8"),
      kind: .hls,
      pageURL: URL(string: "https://example.com/watch"),
      via: ["dom"],
      durationSeconds: 600
    )
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: 2_000_000,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: 187_500_000
    )
    let configured = ConfiguredDownload(base: hlsSource, chosenVideoQuality: quality)
    let expected = Int64((187_500_000.0 * ManualHLSDownloadStrategy.peakDiskUseFactor).rounded())
    #expect(
      useCase.peakDiskUse(
        for: hlsSource,
        configured: configured,
        probedSizeBytes: 99_999,
        hlsEngine: .builtIn
      ) == expected
    )
    #expect(
      useCase.peakDiskUse(for: hlsSource, configured: configured, probedSizeBytes: 99_999) == expected
    )
  }

  @Test func appleEngineKeepsPackagePeakFactor() {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace()),
      hlsEngine: { .apple }
    )
    let hlsSource = DetectedVideoSource(
      url: testURL("https://cdn.example/vod.m3u8"),
      kind: .hls,
      pageURL: URL(string: "https://example.com/watch"),
      via: ["dom"]
    )
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: 50_000
    )
    let configured = ConfiguredDownload(base: hlsSource, chosenVideoQuality: quality)
    #expect(
      useCase.peakDiskUse(
        for: hlsSource,
        configured: configured,
        probedSizeBytes: nil,
        hlsEngine: .apple
      ) == 50_000
    )
  }

  @Test func builtInFreeSpaceCheckUsesPeakFactor() {
    let estimated: Int64 = 1_000_000_000
    let required = Int64((Double(estimated) * ManualHLSDownloadStrategy.peakDiskUseFactor).rounded())
    let reserve = InsufficientSpaceError.reserveBytes
    let available = required + reserve - 1
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(
        diskSpace: FixedDiskSpace(capacity: .known(available))
      ),
      hlsEngine: { .builtIn }
    )
    let hlsSource = DetectedVideoSource(
      url: testURL("https://cdn.example/vod.m3u8"),
      kind: .hls,
      pageURL: URL(string: "https://example.com/watch"),
      via: ["dom"]
    )
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: nil,
      averageBitRate: nil,
      resolution: nil,
      frameRate: nil,
      codecs: nil,
      estimatedBytes: estimated
    )
    let configured = ConfiguredDownload(base: hlsSource, chosenVideoQuality: quality)
    #expect(throws: DownloadError.self) {
      _ = try useCase.startDownload(
        source: hlsSource,
        configured: configured,
        probedSizeBytes: nil,
        session: FailingDownloadSession(),
        hlsEngine: .builtIn
      )
    }
  }

  @Test func insufficientSpacePreventsRequest() {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(
        diskSpace: FixedDiskSpace(capacity: .known(1024))
      )
    )
    let configured = ConfiguredDownload(base: source(kind: .progressive))
    #expect(throws: DownloadError.self) {
      _ = try useCase.startDownload(
        source: source(kind: .progressive),
        configured: configured,
        probedSizeBytes: 50_000_000,
        session: FailingDownloadSession()
      )
    }
  }
}

private struct FailingDownloadSession: DownloadSessioning {
  func download(_ file: Downloadable) -> FileDownloadProducer {
    _ = file
    return FileDownloadProducer { observer, _ in
      observer.send(error: .networkError("should not be called"))
    }
  }

  func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer {
    _ = url
    _ = headers
    return RemoteFileInfoProducer { observer, _ in
      observer.send(error: .networkError("should not be called"))
    }
  }
}
