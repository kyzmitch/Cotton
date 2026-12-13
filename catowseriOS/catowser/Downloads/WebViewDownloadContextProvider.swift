//
//  WebViewDownloadContextProvider.swift
//  catowser
//

import CottonNetworking
import WebKit

@MainActor
final class WebViewDownloadContextProvider: DownloadContextProviding {
  weak var webView: WKWebView?
  private var cachedUserAgent: String?

  func attach(webView: WKWebView?) {
    self.webView = webView
    cachedUserAgent = nil
  }

  func requestHeaders(forMediaURL mediaURL: URL, pageURL: URL?) async -> [String: String] {
    guard let webView else { return [:] }
    var headers: [String: String] = [:]
    if let pageURL {
      headers["Referer"] = pageURL.absoluteString
    }
    if let userAgent = await resolvedUserAgent(in: webView) {
      headers["User-Agent"] = userAgent
    }
    let cookieHeader = await cookieHeader(for: mediaURL, webView: webView)
    if let cookieHeader {
      headers["Cookie"] = cookieHeader
    }
    return headers
  }

  private func resolvedUserAgent(in webView: WKWebView) async -> String? {
    if let custom = webView.customUserAgent, !custom.isEmpty {
      return custom
    }
    if let cachedUserAgent {
      return cachedUserAgent
    }
    let value = await evaluateUserAgent(in: webView)
    cachedUserAgent = value
    return value
  }

  private func evaluateUserAgent(in webView: WKWebView) async -> String? {
    await withCheckedContinuation { continuation in
      webView.evaluateJavaScript("navigator.userAgent") { result, _ in
        continuation.resume(returning: result as? String)
      }
    }
  }

  private func cookieHeader(for mediaURL: URL, webView: WKWebView) async -> String? {
    let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
    let matching = cookies.filter { cookie in
      cookie.matches(mediaURL) || mediaURL.host?.hasSuffix(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) == true
    }
    guard !matching.isEmpty else { return nil }
    return matching.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
  }
}

private extension HTTPCookie {
  func matches(_ url: URL) -> Bool {
    guard let host = url.host?.lowercased() else { return false }
    let domain = domain.lowercased().hasPrefix(".") ? String(domain.dropFirst()) : domain.lowercased()
    guard host == domain || host.hasSuffix("." + domain) else { return false }
    if !path.isEmpty, !url.path.hasPrefix(path) {
      return false
    }
    if let expiresDate, expiresDate < Date() {
      return false
    }
    return true
  }
}