//
//  DiskSpaceProviding.swift
//  CottonNetworking
//

import Foundation
import CottonLogs

public enum DiskSpacePolicy {
  /// Headroom kept on disk for every download check (100 MB initial).
  public static let reserveBytes: Int64 = 100 * 1024 * 1024
}

public enum AvailableDiskSpace: Equatable, Sendable {
  case known(Int64)
  case unknown
}

public protocol DiskSpaceProviding: Sendable {
  func availableCapacityBytes() -> AvailableDiskSpace
}

public struct VolumeDiskSpaceProvider: DiskSpaceProviding {
  private let documentsDirectory: URL

  public init(documentsDirectory: URL? = nil) {
    if let documentsDirectory {
      self.documentsDirectory = documentsDirectory
    } else {
      self.documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory())
    }
  }

  public func availableCapacityBytes() -> AvailableDiskSpace {
    if let important = readCapacity(for: .volumeAvailableCapacityForImportantUsageKey) {
      return .known(important)
    }
    if let ordinary = readCapacity(for: .volumeAvailableCapacityKey) {
      return .known(ordinary)
    }
    CottonLogger.downloads.warning("disk space keys unavailable; proceeding without pre-check")
    return .unknown
  }

  private func readCapacity(for key: URLResourceKey) -> Int64? {
    guard let values = try? documentsDirectory.resourceValues(forKeys: [key]),
      let capacity = values.allValues[key] as? Int64 else {
      return nil
    }
    return capacity
  }
}