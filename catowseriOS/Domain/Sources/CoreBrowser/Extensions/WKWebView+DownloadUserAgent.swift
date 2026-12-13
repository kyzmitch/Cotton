//
//  WKWebView+DownloadUserAgent.swift
//  CoreBrowser
//

import WebKit

extension WKWebView {
  @MainActor
  public func evaluateNavigatorUserAgent() async -> String? {
    await withCheckedContinuation { continuation in
      evaluateJavaScript("navigator.userAgent") { result, _ in
        continuation.resume(returning: result as? String)
      }
    }
  }
}