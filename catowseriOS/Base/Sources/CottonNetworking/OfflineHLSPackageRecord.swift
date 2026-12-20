//
//  OfflineHLSPackageRecord.swift
//  CottonNetworking
//

import Foundation

public struct OfflineHLSPackageRecord: Codable, Equatable, Sendable, Identifiable {
  public let id: UUID
  public let relativePath: String
  public let assetTitle: String
  public let sizeBytes: Int64
  public let downloadedAt: Date

  public init(
    id: UUID = UUID(),
    relativePath: String,
    assetTitle: String,
    sizeBytes: Int64,
    downloadedAt: Date = Date()
  ) {
    self.id = id
    self.relativePath = relativePath
    self.assetTitle = assetTitle
    self.sizeBytes = sizeBytes
    self.downloadedAt = downloadedAt
  }

  public func resolvedURL(homeDirectory: String = NSHomeDirectory()) -> URL {
    HLSOfflinePackagePathResolver.absoluteURL(relativePath: relativePath, homeDirectory: homeDirectory)
  }

  /// Apple HLS downloads persist `assetTitle` as the source file stem, plus a quality suffix when a variant was chosen.
  public func matchesSourceFileName(_ fileName: String) -> Bool {
    HLSQualityVariantFileName(assetTitle).matches(stem: fileName)
  }
}
