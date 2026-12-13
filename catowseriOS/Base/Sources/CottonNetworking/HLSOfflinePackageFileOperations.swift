//
//  HLSOfflinePackageFileOperations.swift
//  CottonNetworking
//

import Foundation

public enum HLSOfflinePackageFileOperations {
  public static func directoryByteSize(at url: URL, fileManager: FileManager = .default) -> Int64 {
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]
    guard let enumerator = fileManager.enumerator(
      at: url,
      includingPropertiesForKeys: Array(keys),
      options: [.skipsHiddenFiles]
    ) else {
      return 0
    }
    var total: Int64 = 0
    for case let fileURL as URL in enumerator {
      guard let values = try? fileURL.resourceValues(forKeys: keys),
            values.isRegularFile == true else {
        continue
      }
      if let allocated = values.totalFileAllocatedSize {
        total += Int64(allocated)
      } else if let fileSize = values.fileSize {
        total += Int64(fileSize)
      }
    }
    return total
  }

  public static func setExcludedFromBackup(at packageURL: URL) throws {
    var resourceValues = URLResourceValues()
    resourceValues.isExcludedFromBackup = true
    var mutableURL = packageURL
    try mutableURL.setResourceValues(resourceValues)
  }

  public static func removePackage(at packageURL: URL, fileManager: FileManager = .default) {
    try? fileManager.removeItem(at: packageURL)
  }
}