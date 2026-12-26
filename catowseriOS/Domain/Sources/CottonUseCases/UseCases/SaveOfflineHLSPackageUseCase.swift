//
//  SaveOfflineHLSPackageUseCase.swift
//  CottonUseCases
//

import CottonNetworking
import Foundation

public protocol SaveOfflineHLSPackageUseCase: Sendable {
  func execute(packageURL: URL, assetTitle: String) throws -> OfflineHLSPackageRecord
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
    guard let relativePath = packageURL.offlinePackageRelativePath(
      homeDirectory: configuration.homeDirectory
    ) else {
      throw DownloadError.noCorrectDownloadDestination
    }
    let resolvedURL = URL.offlinePackageAbsoluteURL(
      relativePath: relativePath,
      homeDirectory: configuration.homeDirectory
    )
    guard configuration.fileManager.fileExists(atPath: resolvedURL.path) else {
      throw DownloadError.noCorrectDownloadDestination
    }

    let sizeBytes = resolvedURL.directoryByteSize(fileManager: configuration.fileManager)

    do {
      try resolvedURL.setExcludedFromBackup()
      let record = OfflineHLSPackageRecord(
        relativePath: relativePath,
        assetTitle: assetTitle,
        sizeBytes: sizeBytes
      )
      try store.save(record)
      return record
    } catch {
      resolvedURL.removeOfflinePackage(fileManager: configuration.fileManager)
      throw error
    }
  }
}
