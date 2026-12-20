import CottonNetworking
import Foundation
import Testing
@testable import CottonUseCases

@Suite
struct OfflineHLSPackageUseCaseTests {
  private final class InMemoryOfflineHLSPackageStore: OfflineHLSPackageStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var records: [OfflineHLSPackageRecord] = []

    func allRecords() throws -> [OfflineHLSPackageRecord] {
      lock.lock()
      defer { lock.unlock() }
      return records
    }

    func save(_ record: OfflineHLSPackageRecord) throws {
      lock.lock()
      records.removeAll { $0.id == record.id || $0.relativePath == record.relativePath }
      records.append(record)
      lock.unlock()
    }

    func delete(recordID: UUID) throws {
      lock.lock()
      guard records.contains(where: { $0.id == recordID }) else {
        lock.unlock()
        throw OfflineHLSPackageStoreError.recordNotFound
      }
      records.removeAll { $0.id == recordID }
      lock.unlock()
    }

    func replaceAll(_ records: [OfflineHLSPackageRecord]) throws {
      lock.lock()
      self.records = records
      lock.unlock()
    }
  }

  private struct Fixture {
    let home: URL
    let store: InMemoryOfflineHLSPackageStore
    let configuration: OfflineHLSPackagePersistenceConfiguration

    init() throws {
      home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
      try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
      store = InMemoryOfflineHLSPackageStore()
      configuration = OfflineHLSPackagePersistenceConfiguration(
        homeDirectory: home.path,
        fileManager: .default
      )
    }

    func packageURL(name: String = "clip.movpkg") throws -> URL {
      let relative = "Library/com.apple.UserManagedAssets.TEST/\(name)"
      let url = HLSOfflinePackagePathResolver.absoluteURL(relativePath: relative, homeDirectory: home.path)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
      let payload = url.appendingPathComponent("payload.bin")
      try Data(repeating: 0xAB, count: 4096).write(to: payload)
      return url
    }
  }

  @Test func missingPackageIsNotFinished() throws {
    let fixture = try Fixture()
    let save = SaveOfflineHLSPackageUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )
    let missing = fixture.home.appendingPathComponent("Library/missing.movpkg", isDirectory: true)

    #expect(throws: DownloadError.self) {
      _ = try save.execute(packageURL: missing, assetTitle: "clip")
    }
    #expect(try fixture.store.allRecords().isEmpty)
  }

  @Test func lowFreeSpaceStillKeepsFinishedPackageAndRecord() throws {
    let fixture = try Fixture()
    let package = try fixture.packageURL()
    let save = SaveOfflineHLSPackageUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )

    let record = try save.execute(packageURL: package, assetTitle: "clip")
    #expect(FileManager.default.fileExists(atPath: package.path))
    #expect(try fixture.store.allRecords() == [record])
  }

  @Test func successfulSavePersistsRelativeRecordAndBackupExclusion() throws {
    let fixture = try Fixture()
    let package = try fixture.packageURL()
    let save = SaveOfflineHLSPackageUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )

    let record = try save.execute(packageURL: package, assetTitle: "clip")
    #expect(record.relativePath.contains("clip.movpkg"))
    let values = try package.resourceValues(forKeys: [.isExcludedFromBackupKey])
    #expect(values.isExcludedFromBackup == true)
    #expect(try fixture.store.allRecords() == [record])
  }

  @Test func deleteRemovesPackageAndRecord() throws {
    let fixture = try Fixture()
    let package = try fixture.packageURL()
    let save = SaveOfflineHLSPackageUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )
    let record = try save.execute(packageURL: package, assetTitle: "clip")
    let delete = DeleteOfflineHLSPackageUseCaseImpl(store: fixture.store, configuration: fixture.configuration)
    try delete.execute(recordID: record.id)

    #expect(FileManager.default.fileExists(atPath: package.path) == false)
    #expect(try fixture.store.allRecords().isEmpty)
  }

  @Test func reconcileDropsStaleRecordsAndDeletesOrphans() throws {
    let fixture = try Fixture()
    let knownPackage = try fixture.packageURL(name: "known.movpkg")
    let orphanPackage = try fixture.packageURL(name: "orphan.movpkg")
    let staleRecord = OfflineHLSPackageRecord(
      relativePath: "Library/missing.movpkg",
      assetTitle: "stale",
      sizeBytes: 1
    )
    let knownRelativePath = try #require(
      HLSOfflinePackagePathResolver.relativePath(from: knownPackage, homeDirectory: fixture.home.path)
    )
    let knownRecord = OfflineHLSPackageRecord(
      relativePath: knownRelativePath,
      assetTitle: "known",
      sizeBytes: 1
    )
    try fixture.store.save(staleRecord)
    try fixture.store.save(knownRecord)

    let reconcile = ReconcileOfflineHLSPackagesUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )
    let result = try reconcile.execute(protectedRelativePaths: [])
    #expect(result.removedStaleRecords == 1)
    #expect(result.deletedOrphanPackages == 1)
    #expect(FileManager.default.fileExists(atPath: orphanPackage.path) == false)
    #expect(FileManager.default.fileExists(atPath: knownPackage.path))
    #expect(try fixture.store.allRecords() == [knownRecord])
  }

  @Test func listReturnsExistingPackagesNewestFirst() throws {
    let fixture = try Fixture()
    let olderPackage = try fixture.packageURL(name: "older.movpkg")
    let newerPackage = try fixture.packageURL(name: "newer.movpkg")
    let olderRelative = try #require(
      HLSOfflinePackagePathResolver.relativePath(from: olderPackage, homeDirectory: fixture.home.path)
    )
    let newerRelative = try #require(
      HLSOfflinePackagePathResolver.relativePath(from: newerPackage, homeDirectory: fixture.home.path)
    )
    let older = OfflineHLSPackageRecord(
      relativePath: olderRelative,
      assetTitle: "older",
      sizeBytes: 1,
      downloadedAt: Date(timeIntervalSince1970: 10)
    )
    let newer = OfflineHLSPackageRecord(
      relativePath: newerRelative,
      assetTitle: "newer_720p",
      sizeBytes: 2,
      downloadedAt: Date(timeIntervalSince1970: 20)
    )
    let missing = OfflineHLSPackageRecord(
      relativePath: "Library/missing.movpkg",
      assetTitle: "missing",
      sizeBytes: 3
    )
    try fixture.store.save(older)
    try fixture.store.save(newer)
    try fixture.store.save(missing)

    let list = ListOfflineHLSPackagesUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )
    #expect(try list.execute() == [newer, older])
    #expect(newer.matchesSourceFileName("newer"))
    #expect(!older.matchesSourceFileName("newer"))
  }

  @Test func reconcileSkipsProtectedInFlightPackage() throws {
    let fixture = try Fixture()
    let inFlight = try fixture.packageURL(name: "inflight.movpkg")
    let relative = try #require(
      HLSOfflinePackagePathResolver.relativePath(from: inFlight, homeDirectory: fixture.home.path)
    )
    let reconcile = ReconcileOfflineHLSPackagesUseCaseImpl(
      store: fixture.store,
      configuration: fixture.configuration
    )
    let result = try reconcile.execute(protectedRelativePaths: [relative])
    #expect(result.deletedOrphanPackages == 0)
    #expect(FileManager.default.fileExists(atPath: inFlight.path))
  }
}
