//
//  HTTPURLResponse+DownloadFileExtension.swift
//  CottonNetworking
//

import Foundation

extension HTTPURLResponse {
  /// Resolves a file extension from response metadata and fallbacks.
  public func resolvedDownloadFileExtension(
    requestURL: URL,
    mimeType: String?,
    kindDefault: String? = "mp4"
  ) -> String? {
    if let fromDisposition = Self.fileExtensionFromContentDisposition(
      value(forHTTPHeaderField: "Content-Disposition")
    ) {
      return fromDisposition
    }
    if let pathExt = requestURL.pathExtension.nilIfEmpty {
      return pathExt.lowercased()
    }
    if let mimeType,
      let fromMIME = Self.fileExtensionFromMIME(mimeType) {
      return fromMIME
    }
    return kindDefault
  }

  static func fileExtensionFromContentDisposition(_ header: String?) -> String? {
    guard let header else { return nil }
    let filenamePattern = #"filename\*?=(?:UTF-8''|")?([^\";]+)"#
    guard let regex = try? NSRegularExpression(pattern: filenamePattern, options: .caseInsensitive),
      let match = regex.firstMatch(in: header, range: NSRange(header.startIndex..., in: header)),
      let range = Range(match.range(at: 1), in: header) else {
      return nil
    }
    let filename = String(header[range]).removingPercentEncoding ?? String(header[range])
    let ext = (filename as NSString).pathExtension
    return ext.nilIfEmpty?.lowercased()
  }

  static func fileExtensionFromMIME(_ mimeType: String) -> String? {
    let normalized = mimeType.lowercased().split(separator: ";", maxSplits: 1).first.map(String.init) ?? mimeType.lowercased()
    switch normalized {
    case "video/mp4", "application/mp4":
      return "mp4"
    case "video/quicktime":
      return "mov"
    case "video/webm":
      return "webm"
    case "application/vnd.apple.mpegurl", "application/x-mpegurl":
      return "m3u8"
    case "application/dash+xml":
      return "mpd"
    default:
      return nil
    }
  }
}

private extension String {
  var nilIfEmpty: String? {
    isEmpty ? nil : self
  }
}