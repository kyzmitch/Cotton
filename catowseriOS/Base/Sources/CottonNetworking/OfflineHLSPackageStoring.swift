//
//  OfflineHLSPackageStoring.swift
//  CottonNetworking
//

import Foundation

public protocol OfflineHLSPackageStoring: Sendable {
  func allRecords() throws -> [OfflineHLSPackageRecord]
  func save(_ record: OfflineHLSPackageRecord) throws
  func delete(recordID: UUID) throws
  func replaceAll(_ records: [OfflineHLSPackageRecord]) throws
}

public enum OfflineHLSPackageStoreError: Error, Equatable {
  case encodingFailed
  case decodingFailed
  case recordNotFound
}