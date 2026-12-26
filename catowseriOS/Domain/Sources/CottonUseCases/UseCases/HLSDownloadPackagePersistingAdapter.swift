//
//  HLSDownloadPackagePersistingAdapter.swift
//  CottonUseCases
//

import CottonNetworking
import Foundation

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
    try delete.execute(input: .packageURL(packageURL))
  }
}
