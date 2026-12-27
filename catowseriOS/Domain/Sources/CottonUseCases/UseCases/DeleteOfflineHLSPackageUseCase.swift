//
//  DeleteOfflineHLSPackageUseCase.swift
//  CottonUseCases
//

import CottonNetworking
import Foundation

public enum DeleteOfflineHLSPackageInput: Equatable, Sendable {
  case recordID(UUID)
  case packageURL(URL)
}

public protocol DeleteOfflineHLSPackageUseCase: Sendable {
  func execute(input: DeleteOfflineHLSPackageInput) throws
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

  public func execute(input: DeleteOfflineHLSPackageInput) throws {
    switch input {
    case .recordID(let recordID):
      try delete(recordID: recordID)
    case .packageURL(let packageURL):
      try delete(packageURL: packageURL)
    }
  }

  private func delete(recordID: UUID) throws {
    let records = try store.allRecords()
    guard let record = records.first(where: { $0.id == recordID }) else {
      throw OfflineHLSPackageStoreError.recordNotFound
    }
    removePackageAndRecord(record)
  }

  private func delete(packageURL: URL) throws {
    guard let relativePath = packageURL.offlinePackageRelativePath(
      homeDirectory: configuration.homeDirectory
    ) else {
      packageURL.removeOfflinePackage(fileManager: configuration.fileManager)
      return
    }
    let records = try store.allRecords()
    if let record = records.first(where: { $0.relativePath == relativePath }) {
      removePackageAndRecord(record)
      return
    }
    let resolvedURL = URL.offlinePackageAbsoluteURL(
      relativePath: relativePath,
      homeDirectory: configuration.homeDirectory
    )
    resolvedURL.removeOfflinePackage(fileManager: configuration.fileManager)
  }

  private func removePackageAndRecord(_ record: OfflineHLSPackageRecord) {
    let resolvedURL = record.resolvedURL(homeDirectory: configuration.homeDirectory)
    resolvedURL.removeOfflinePackage(fileManager: configuration.fileManager)
    try? store.delete(recordID: record.id)
  }
}
