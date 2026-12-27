//
//  ReconcileOfflineHLSPackagesUseCase.swift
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

public protocol ReconcileOfflineHLSPackagesUseCase: Sendable {
  func execute(protectedRelativePaths: Set<String>) throws -> OfflineHLSPackageReconcileResult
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
    let discovered = URL.discoverManagedAssetPackages(
      homeDirectory: configuration.homeDirectory
    )
    for packageURL in discovered {
      guard let relativePath = packageURL.offlinePackageRelativePath(
        homeDirectory: configuration.homeDirectory
      ) else {
        continue
      }
      if knownRelativePaths.contains(relativePath) || protectedRelativePaths.contains(relativePath) {
        continue
      }
      packageURL.removeOfflinePackage(fileManager: configuration.fileManager)
      deletedOrphanPackages += 1
    }

    try store.replaceAll(surviving)
    return OfflineHLSPackageReconcileResult(
      removedStaleRecords: removedStaleRecords,
      deletedOrphanPackages: deletedOrphanPackages
    )
  }
}
