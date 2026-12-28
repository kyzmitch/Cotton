//
//  HLSDownloadPackagePersisting.swift
//  CottonNetworking
//

import Foundation

public protocol HLSDownloadPackagePersisting: Sendable {
  func finishSuccessfulDownload(packageURL: URL, assetTitle: String) throws -> URL
  func removePersistedPackage(packageURL: URL) throws
}

public struct PassThroughHLSDownloadPackagePersisting: HLSDownloadPackagePersisting {
  public init() {}

  public func finishSuccessfulDownload(packageURL: URL, assetTitle: String) throws -> URL {
    _ = assetTitle
    return packageURL
  }

  public func removePersistedPackage(packageURL: URL) throws {
    _ = packageURL
  }
}