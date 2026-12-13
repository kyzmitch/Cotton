//
//  JSONOfflineHLSPackageStore.swift
//  CottonNetworking
//

import Foundation

public final class JSONOfflineHLSPackageStore: OfflineHLSPackageStoring, @unchecked Sendable {
  public static func defaultFileURL(fileManager: FileManager = .default) throws -> URL {
    let supportDirectory = try fileManager.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    return supportDirectory.appendingPathComponent("cotton-offline-hls-packages.json")
  }

  private let lock = NSLock()
  private let fileURL: URL
  private let fileManager: FileManager

  public init(fileURL: URL, fileManager: FileManager = .default) {
    self.fileURL = fileURL
    self.fileManager = fileManager
  }

  public func allRecords() throws -> [OfflineHLSPackageRecord] {
    lock.lock()
    defer { lock.unlock() }
    return try readRecordsFromDisk()
  }

  public func save(_ record: OfflineHLSPackageRecord) throws {
    lock.lock()
    defer { lock.unlock() }
    var records = try readRecordsFromDisk()
    records.removeAll { $0.id == record.id || $0.relativePath == record.relativePath }
    records.append(record)
    try writeRecordsToDisk(records)
  }

  public func delete(recordID: UUID) throws {
    lock.lock()
    defer { lock.unlock() }
    var records = try readRecordsFromDisk()
    guard records.contains(where: { $0.id == recordID }) else {
      throw OfflineHLSPackageStoreError.recordNotFound
    }
    records.removeAll { $0.id == recordID }
    try writeRecordsToDisk(records)
  }

  public func replaceAll(_ records: [OfflineHLSPackageRecord]) throws {
    lock.lock()
    defer { lock.unlock() }
    try writeRecordsToDisk(records)
  }

  private func readRecordsFromDisk() throws -> [OfflineHLSPackageRecord] {
    guard fileManager.fileExists(atPath: fileURL.path) else {
      return []
    }
    let data = try Data(contentsOf: fileURL)
    guard let decoded = try? JSONDecoder().decode([OfflineHLSPackageRecord].self, from: data) else {
      throw OfflineHLSPackageStoreError.decodingFailed
    }
    return decoded
  }

  private func writeRecordsToDisk(_ records: [OfflineHLSPackageRecord]) throws {
    let directory = fileURL.deletingLastPathComponent()
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let data = try? encoder.encode(records) else {
      throw OfflineHLSPackageStoreError.encodingFailed
    }
    try data.write(to: fileURL, options: .atomic)
  }
}