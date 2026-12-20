//
//  DetectedVideoSource+Downloadable.swift
//  CottonUseCases
//

import CottonNetworking
import CottonPlugins
import Foundation

extension DetectedVideoSource: Downloadable, VideoDurationProvidingDownloadable, HLSProtectionFlagProviding {
  public var qualityListingDurationSeconds: Double? { durationSeconds }
  public var sourceMarkedProtected: Bool { isProtected }
  public var hostname: String {
    pageURL?.host ?? url.host ?? "unknown_host"
  }

  /// Detected sources are stored with a resolved media extension (`mp4`, …).
  /// Lookup must try those extensions; the protocol default (`nil`) only matches
  /// legacy Instagram directory destinations.
  public func fileAtDestination() -> URL? {
    existingDownloadedMediaFile(matchingExtensions: downloadedMediaLookupExtensions)
  }

  private var downloadedMediaLookupExtensions: [String] {
    var extensions: [String] = []
    func append(_ ext: String?) {
      guard let ext, !ext.isEmpty else { return }
      let lowered = ext.lowercased()
      if !extensions.contains(lowered) {
        extensions.append(lowered)
      }
    }
    append(url.pathExtension)
    if let mimeType {
      append(Self.fileExtension(fromMIME: mimeType))
    }
    append("mp4")
    ["m4v", "mov", "webm", "mkv", "mp3", "m4a", "aac", "ogg"].forEach { append($0) }
    return extensions
  }

  private static func fileExtension(fromMIME mimeType: String) -> String? {
    let normalized = mimeType.lowercased().split(separator: ";", maxSplits: 1).first.map(String.init)
      ?? mimeType.lowercased()
    switch normalized {
    case "video/mp4", "application/mp4":
      return "mp4"
    case "video/quicktime":
      return "mov"
    case "video/webm":
      return "webm"
    case "audio/mpeg":
      return "mp3"
    case "audio/mp4":
      return "m4a"
    case "audio/aac":
      return "aac"
    default:
      return nil
    }
  }
}
