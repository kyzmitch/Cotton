//
//  HLSOfflinePackagePathResolver.swift
//  CottonNetworking
//

import Foundation

/// Resolves `.movpkg` paths relative to the app home directory (`NSHomeDirectory`).
extension URL {
  public func offlinePackageRelativePath(homeDirectory: String = NSHomeDirectory()) -> String? {
    path.offlinePackageRelativePath(homeDirectory: homeDirectory)
  }

  public static func offlinePackageAbsoluteURL(
    relativePath: String,
    homeDirectory: String = NSHomeDirectory()
  ) -> URL {
    URL(fileURLWithPath: homeDirectory, isDirectory: true).appendingPathComponent(relativePath)
  }

  public static func discoverManagedAssetPackages(homeDirectory: String = NSHomeDirectory()) -> [URL] {
    let libraryURL = URL(fileURLWithPath: homeDirectory, isDirectory: true).appendingPathComponent("Library")
    guard let entries = try? FileManager.default.contentsOfDirectory(
      at: libraryURL,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else {
      return []
    }

    var packages: [URL] = []
    for entry in entries where entry.lastPathComponent.hasPrefix("com.apple.UserManagedAssets") {
      guard let enumerator = FileManager.default.enumerator(
        at: entry,
        includingPropertiesForKeys: [.isDirectoryKey],
        options: [.skipsHiddenFiles]
      ) else {
        continue
      }
      for case let item as URL in enumerator {
        if item.pathExtension == "movpkg" || item.lastPathComponent.hasSuffix(".movpkg") {
          packages.append(item)
        }
      }
    }
    return packages
  }
}

extension String {
  public func offlinePackageRelativePath(homeDirectory: String) -> String? {
    let normalizedAbsolute = normalizedOfflinePackagePath(resolveSymlinks: false)
    let normalizedHome = homeDirectory.normalizedOfflinePackagePath(resolveSymlinks: false)

    if normalizedAbsolute == normalizedHome {
      return nil
    }

    let homePrefix = normalizedHome.hasSuffix("/") ? normalizedHome : normalizedHome + "/"
    if normalizedAbsolute.hasPrefix(homePrefix) {
      let relative = String(normalizedAbsolute.dropFirst(homePrefix.count))
      return relative.isEmpty ? nil : relative
    }

    let containerID = (normalizedHome as NSString).lastPathComponent
    guard !containerID.isEmpty else { return nil }
    let anchor = "/Application/\(containerID)/"
    if let range = normalizedAbsolute.range(of: anchor) {
      let relative = String(normalizedAbsolute[range.upperBound...])
      return relative.isEmpty ? nil : relative
    }

    return nil
  }

  public func normalizedOfflinePackagePath(resolveSymlinks: Bool) -> String {
    var normalized = (self as NSString).standardizingPath
    if normalized.hasPrefix("/.nofollow") {
      normalized = String(normalized.dropFirst("/.nofollow".count))
    }
    if normalized.hasPrefix("/private/var/") {
      normalized = "/var/" + normalized.dropFirst("/private/var/".count)
    } else if normalized == "/private/var" {
      normalized = "/var"
    }
    if resolveSymlinks, FileManager.default.fileExists(atPath: self) {
      normalized = (self as NSString).resolvingSymlinksInPath.normalizedOfflinePackagePath(resolveSymlinks: false)
    }
    return normalized
  }
}
