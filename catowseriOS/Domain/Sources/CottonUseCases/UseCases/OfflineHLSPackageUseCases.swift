//
//  OfflineHLSPackageUseCases.swift
//  CottonUseCases
//

import CottonNetworking
import Foundation

public struct OfflineHLSPackageReconcileResult: Equatable, Sendable {
  public let removedStaleRecords: Int
  public let deletedOrphanPackages: Int

  public init(removedStaleRecords: Int, deletedOrphanPackages: Int) {
    self.removedStaleRecords = removedStaleRecords
    self.deletedOrphanPackages = deletedOrphanPackages
  }
}

public protocol SaveOfflineHLSPackageUseCase: Sendable {
  func execute(packageURL: URL, assetTitle: String) throws -> OfflineHLSPackageRecord
}

public protocol DeleteOfflineHLSPackageUseCase: Sendable {
  func execute(recordID: UUID) throws
  func execute(packageURL: URL) throws
}

public protocol ReconcileOfflineHLSPackagesUseCase: Sendable {
  func execute(protectedRelativePaths: Set<String>) throws -> OfflineHLSPackageReconcileResult
}

public protocol ListOfflineHLSPackagesUseCase: Sendable {
  func execute() throws -> [OfflineHLSPackageRecord]
}

public struct OfflineHLSPackagePersistenceConfiguration {
  public let homeDirectory: String
  public let fileManager: FileManager

  public init(homeDirectory: String = NSHomeDirectory(), fileManager: FileManager = .default) {
    self.homeDirectory = homeDirectory
    self.fileManager = fileManager
  }
}

public final class SaveOfflineHLSPackageUseCaseImpl: SaveOfflineHLSPackageUseCase, @unchecked Sendable {
  private let store: OfflineHLSPackageStoring
  private let configuration: OfflineHLSPackagePersistenceConfiguration

  public init(
    store: OfflineHLSPackageStoring,
    configuration: OfflineHLSPackagePersistenceConfiguration = OfflineHLSPackagePersistenceConfiguration()
  ) {
    self.store = store
    self.configuration = configuration
  }

  public func execute(packageURL: URL, assetTitle: String) throws -> OfflineHLSPackageRecord {
    guard let relativePath = HLSOfflinePackagePathResolver.relativePath(
      from: packageURL,
      homeDirectory: configuration.homeDirectory
    ) else {
      throw DownloadError.noCorrectDownloadDestination
    }
    let resolvedURL = HLSOfflinePackagePathResolver.absoluteURL(
      relativePath: relativePath,
      homeDirectory: configuration.homeDirectory
    )
    guard configuration.fileManager.fileExists(atPath: resolvedURL.path) else {
      throw DownloadError.noCorrectDownloadDestination
    }

    let sizeBytes = HLSOfflinePackageFileOperations.directoryByteSize(
      at: resolvedURL,
      fileManager: configuration.fileManager
    )

    do {
      try HLSOfflinePackageFileOperations.setExcludedFromBackup(at: resolvedURL)
      let record = OfflineHLSPackageRecord(
        relativePath: relativePath,
        assetTitle: assetTitle,
        sizeBytes: sizeBytes
      )
      try store.save(record)
      return record
    } catch {
      HLSOfflinePackageFileOperations.removePackage(at: resolvedURL, fileManager: configuration.fileManager)
      throw error
    }
  }
}

public final class HLSDownloadPackagePersistingAdapter: HLSDownloadPackagePersisting, @unchecked Sendable {
  private let save: SaveOfflineHLSPackageUseCase
  private let delete: DeleteOfflineHLSPackageUseCase

  public init(save: SaveOfflineHLSPackageUseCase, delete: DeleteOfflineHLSPackageUseCase) {
    self.save = save
    self.delete = delete
  }

  public func finishSuccessfulDownload(packageURL: URL, assetTitle: String) throws -> URL {
    let record = try save.execute(packageURL: packageURL, assetTitle: assetTitle)
    return record.resolvedURL()
  }

  public func removePersistedPackage(packageURL: URL) throws {
    try delete.execute(packageURL: packageURL)
  }
}

public final class DeleteOfflineHLSPackageUseCaseImpl: DeleteOfflineHLSPackageUseCase, @unchecked Sendable {
  private let store: OfflineHLSPackageStoring
  private let configuration: OfflineHLSPackagePersistenceConfiguration

  public init(
    store: OfflineHLSPackageStoring,
    configuration: OfflineHLSPackagePersistenceConfiguration = OfflineHLSPackagePersistenceConfiguration()
  ) {
    self.store = store
    self.configuration = configuration
  }

  public func execute(recordID: UUID) throws {
    let records = try store.allRecords()
    guard let record = records.first(where: { $0.id == recordID }) else {
      throw OfflineHLSPackageStoreError.recordNotFound
    }
    removePackageAndRecord(record)
  }

  public func execute(packageURL: URL) throws {
    guard let relativePath = HLSOfflinePackagePathResolver.relativePath(
      from: packageURL,
      homeDirectory: configuration.homeDirectory
    ) else {
      HLSOfflinePackageFileOperations.removePackage(at: packageURL, fileManager: configuration.fileManager)
      return
    }
    let records = try store.allRecords()
    if let record = records.first(where: { $0.relativePath == relativePath }) {
      removePackageAndRecord(record)
      return
    }
    let resolvedURL = HLSOfflinePackagePathResolver.absoluteURL(
      relativePath: relativePath,
      homeDirectory: configuration.homeDirectory
    )
    HLSOfflinePackageFileOperations.removePackage(at: resolvedURL, fileManager: configuration.fileManager)
  }

  private func removePackageAndRecord(_ record: OfflineHLSPackageRecord) {
    let resolvedURL = record.resolvedURL(homeDirectory: configuration.homeDirectory)
    HLSOfflinePackageFileOperations.removePackage(at: resolvedURL, fileManager: configuration.fileManager)
    try? store.delete(recordID: record.id)
  }
}

public final class ReconcileOfflineHLSPackagesUseCaseImpl: ReconcileOfflineHLSPackagesUseCase, @unchecked Sendable {
  private let store: OfflineHLSPackageStoring
  private let configuration: OfflineHLSPackagePersistenceConfiguration

  public init(
    store: OfflineHLSPackageStoring,
    configuration: OfflineHLSPackagePersistenceConfiguration = OfflineHLSPackagePersistenceConfiguration()
  ) {
    self.store = store
    self.configuration = configuration
  }

  public func execute(protectedRelativePaths: Set<String>) throws -> OfflineHLSPackageReconcileResult {
    let records = try store.allRecords()
    let surviving = records.filter {
      configuration.fileManager.fileExists(atPath: $0.resolvedURL(homeDirectory: configuration.homeDirectory).path)
    }
    let removedStaleRecords = records.count - surviving.count
    let knownRelativePaths = Set(surviving.map(\.relativePath))

    var deletedOrphanPackages = 0
    let discovered = HLSOfflinePackagePathResolver.discoverManagedAssetPackages(
      homeDirectory: configuration.homeDirectory
    )
    for packageURL in discovered {
      guard let relativePath = HLSOfflinePackagePathResolver.relativePath(
        from: packageURL,
        homeDirectory: configuration.homeDirectory
      ) else {
        continue
      }
      if knownRelativePaths.contains(relativePath) || protectedRelativePaths.contains(relativePath) {
        continue
      }
      HLSOfflinePackageFileOperations.removePackage(at: packageURL, fileManager: configuration.fileManager)
      deletedOrphanPackages += 1
    }

    try store.replaceAll(surviving)
    return OfflineHLSPackageReconcileResult(
      removedStaleRecords: removedStaleRecords,
      deletedOrphanPackages: deletedOrphanPackages
    )
  }
}

public final class ListOfflineHLSPackagesUseCaseImpl: ListOfflineHLSPackagesUseCase, @unchecked Sendable {
  private let store: OfflineHLSPackageStoring
  private let configuration: OfflineHLSPackagePersistenceConfiguration

  public init(
    store: OfflineHLSPackageStoring,
    configuration: OfflineHLSPackagePersistenceConfiguration = OfflineHLSPackagePersistenceConfiguration()
  ) {
    self.store = store
    self.configuration = configuration
  }

  public func execute() throws -> [OfflineHLSPackageRecord] {
    try store.allRecords()
      .filter {
        configuration.fileManager.fileExists(
          atPath: $0.resolvedURL(homeDirectory: configuration.homeDirectory).path
        )
      }
      .sorted { $0.downloadedAt > $1.downloadedAt }
  }
}
