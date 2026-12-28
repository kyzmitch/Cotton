//
//  ListOfflineHLSPackagesUseCase.swift
//  CottonUseCases
//

import CottonNetworking
import Foundation

public protocol ListOfflineHLSPackagesUseCase: Sendable {
  func execute() throws -> [OfflineHLSPackageRecord]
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
