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
struct VideoQualityOptionsUseCaseTests {
  @Test func progressiveStrategyReturnsNoQualityOptions() async throws {
    let useCase = DownloadVideoSourceUseCaseImpl(
      ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace())
    )
    let source = DetectedVideoSource(
      url: testURL("https://cdn.example/a.mp4"),
      kind: .progressive,
      pageURL: URL(string: "https://example.com/watch"),
      via: ["dom"]
    )
    let configured = ConfiguredDownload(base: source)
    let options = try await useCase.qualityOptions(for: source, configured: configured, durationSeconds: 120)
    #expect(options.isEmpty)
  }
}

private struct FixedDiskSpace: DiskSpaceProviding {
  func availableCapacityBytes() -> AvailableDiskSpace { .known(10_000_000_000) }
}
