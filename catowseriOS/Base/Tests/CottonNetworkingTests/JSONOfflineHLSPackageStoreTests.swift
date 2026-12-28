import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct JSONOfflineHLSPackageStoreTests {
  @Test func persistenceSurvivesRecreatedStore() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let fileURL = root.appendingPathComponent("packages.json")
    let record = OfflineHLSPackageRecord(
      relativePath: "Library/pkg.movpkg",
      assetTitle: "clip",
      sizeBytes: 42
    )

    let firstStore = JSONOfflineHLSPackageStore(fileURL: fileURL)
    try firstStore.save(record)

    let secondStore = JSONOfflineHLSPackageStore(fileURL: fileURL)
    let loaded = try secondStore.allRecords()
    #expect(loaded == [record])
  }
}