//
//  HLSOfflinePackagePathResolver.swift
//  CottonNetworking
//

import Foundation

/// Resolves `.movpkg` paths relative to the app home directory (`NSHomeDirectory`).
public enum HLSOfflinePackagePathResolver {
  public static func relativePath(from absoluteURL: URL, homeDirectory: String = NSHomeDirectory()) -> String? {
    relativePath(fromAbsolutePath: absoluteURL.path, homeDirectory: homeDirectory)
  }

  public static func relativePath(fromAbsolutePath absolutePath: String, homeDirectory: String) -> String? {
    let normalizedAbsolute = normalizePath(absolutePath, resolveSymlinks: false)
    let normalizedHome = normalizePath(homeDirectory, resolveSymlinks: false)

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

  public static func absoluteURL(relativePath: String, homeDirectory: String = NSHomeDirectory()) -> URL {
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

  public static func normalizePath(_ path: String, resolveSymlinks: Bool) -> String {
    var normalized = (path as NSString).standardizingPath
    if normalized.hasPrefix("/.nofollow") {
      normalized = String(normalized.dropFirst("/.nofollow".count))
    }
    if normalized.hasPrefix("/private/var/") {
      normalized = "/var/" + normalized.dropFirst("/private/var/".count)
    } else if normalized == "/private/var" {
      normalized = "/var"
    }
    if resolveSymlinks, FileManager.default.fileExists(atPath: path) {
      normalized = normalizePath((path as NSString).resolvingSymlinksInPath, resolveSymlinks: false)
    }
    return normalized
  }
}