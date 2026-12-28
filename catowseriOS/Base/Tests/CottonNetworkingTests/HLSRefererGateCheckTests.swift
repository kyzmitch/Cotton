import Foundation
import Testing
@testable import CottonNetworking

@Suite(.serialized)
struct HLSRefererGateCheckTests {
  @Test func refererGatedPlaylistDownloadsOnlyWithPageReferer() async throws {
    guard ProcessInfo.processInfo.environment["CHECK_HLS_REFERER_GATE"] == "1" else {
      return
    }
    let documents = FileManager.default.temporaryDirectory
      .appendingPathComponent("referer-docs-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: documents) }

    let engine = HLSManualDownloadEngine(documentsDirectory: documents)
    let gatedURL = URL(string: "http://127.0.0.1:8765/gate/referer/smoke-ts/index.m3u8")
      ?? URL(fileURLWithPath: "/")

    let denied = HLSManualDownloadFile(
      url: gatedURL,
      requestHeaders: ["User-Agent": "CottonGateCheck/1.0"],
      fileName: "gated-denied",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    await #expect(throws: DownloadError.self) {
      _ = try await engine.download(
        file: denied,
        chosenQuality: nil,
        preference: .highest,
        durationSeconds: nil,
        progress: { _ in }
      )
    }

    let allowed = HLSManualDownloadFile(
      url: gatedURL,
      requestHeaders: [
        "Referer": "https://example.com/gate/referer/watch",
        "User-Agent": "CottonGateCheck/1.0"
      ],
      fileName: "gated-allowed",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    let output = try await engine.download(
      file: allowed,
      chosenQuality: nil,
      preference: .highest,
      durationSeconds: nil,
      progress: { _ in }
    )
    #expect(output.pathExtension == "mp4")
    #expect(FileManager.default.fileExists(atPath: output.path))
    let size = (try FileManager.default.attributesOfItem(atPath: output.path)[.size] as? NSNumber)?.intValue ?? 0
    #expect(size > 0)
    print("HLS_REFERER_GATE output=\(output.path) size=\(size)")
  }
}
