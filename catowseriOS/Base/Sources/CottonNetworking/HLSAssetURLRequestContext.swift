//
//  HLSAssetURLRequestContext.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

@available(macOS 13, iOS 16, *)
public enum HLSAssetURLRequestContext {
  public static func avURLAssetOptions(
    url: URL,
    requestHeaders: [String: String]
  ) -> [String: Any] {
    var options: [String: Any] = [:]
    if let userAgent = requestHeaders.firstValue(forHeaderName: "User-Agent"), !userAgent.isEmpty {
      options[AVURLAssetHTTPUserAgentKey] = userAgent
    }
    let cookies = httpCookies(from: requestHeaders, for: url)
    if !cookies.isEmpty {
      options[AVURLAssetHTTPCookiesKey] = cookies
    }
    return options
  }

  static func httpCookies(from headers: [String: String], for url: URL) -> [HTTPCookie] {
    guard let cookieHeader = headers.firstValue(forHeaderName: "Cookie"), !cookieHeader.isEmpty else {
      return []
    }
    let host = url.host ?? ""
    return cookieHeader
      .split(separator: ";")
      .compactMap { segment -> HTTPCookie? in
        let trimmed = segment.trimmingCharacters(in: .whitespaces)
        guard let separator = trimmed.firstIndex(of: "=") else { return nil }
        let name = String(trimmed[..<separator]).trimmingCharacters(in: .whitespaces)
        let valueStart = trimmed.index(after: separator)
        let value = String(trimmed[valueStart...]).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        return HTTPCookie(properties: [
          .domain: host,
          .path: "/",
          .name: name,
          .value: value,
          .version: 0,
        ])
      }
  }
}

private extension Dictionary where Key == String, Value == String {
  func firstValue(forHeaderName name: String) -> String? {
    for (key, value) in self where key.caseInsensitiveCompare(name) == .orderedSame {
      return value
    }
    return nil
  }
}
