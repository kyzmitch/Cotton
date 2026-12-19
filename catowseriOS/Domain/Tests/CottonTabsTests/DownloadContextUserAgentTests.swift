//
//  DownloadContextUserAgentTests.swift
//  CottonTabsTests
//

import CoreBrowser
import CottonNetworking
import Foundation
import ObjectiveC
import Testing
import WebKit

@MainActor
@Suite(.serialized)
struct DownloadContextUserAgentTests {
  private let fixtureOS = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 1)

  private func mediaURL() throws -> URL {
    try #require(URL(string: "https://cdn.example.com/video.mp4"))
  }

  private func pageURL() throws -> URL {
    try #require(URL(string: "https://example.com/watch"))
  }

  @Test(arguments: WebUserAgent.allCases)
  func navigatorUserAgentMatchesPreset(agent: WebUserAgent) async throws {
    let resolved = agent.resolvedSettings(idiom: .phone, osVersion: fixtureOS)
    let webView = agent.makeWebView(idiom: .phone, osVersion: fixtureOS)
    try await webView.loadHTMLAndWaitForFinish()

    let navigatorUA = try await webView.stringFromJavaScript("navigator.userAgent")
    if let custom = resolved.customUserAgent {
      #expect(navigatorUA == custom)
    } else if let applicationName = resolved.applicationNameForUserAgent {
      #expect(navigatorUA.contains(applicationName))
    } else {
      #expect(!navigatorUA.isEmpty)
    }
  }

  @Test(arguments: WebUserAgent.allCases)
  func downloadContextReturnsSameUserAgent(agent: WebUserAgent) async throws {
    let webView = agent.makeWebView(idiom: .phone, osVersion: fixtureOS)
    try await webView.loadHTMLAndWaitForFinish()

    let navigatorUA = try await webView.stringFromJavaScript("navigator.userAgent")
    let provider = WebViewDownloadContextProvider()
    provider.attach(webView: webView)
    let headers = await provider.requestHeaders(forMediaURL: try mediaURL(), pageURL: try pageURL())
    #expect(headers["User-Agent"] == navigatorUA)
  }

  @Test
  func customUserAgentOverridesNavigatorEvaluation() async throws {
    let webView = WebUserAgent.webKitDefault.makeWebView(idiom: .phone, osVersion: fixtureOS)
    webView.customUserAgent = "CottonDownloadTestAgent/1.0"
    try await webView.loadHTMLAndWaitForFinish()

    let provider = WebViewDownloadContextProvider()
    provider.attach(webView: webView)
    let headers = await provider.requestHeaders(forMediaURL: try mediaURL(), pageURL: try pageURL())
    #expect(headers["User-Agent"] == "CottonDownloadTestAgent/1.0")

    let navigatorUA = try await webView.stringFromJavaScript("navigator.userAgent")
    #expect(navigatorUA == "CottonDownloadTestAgent/1.0")
  }
}

private extension WKWebView {
  func loadHTMLAndWaitForFinish() async throws {
    let baseURL = try #require(URL(string: "https://example.com"))
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      class NavigationDelegate: NSObject, WKNavigationDelegate {
        var continuation: CheckedContinuation<Void, Error>?
        var didFinish = false

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
          guard !didFinish else { return }
          didFinish = true
          continuation?.resume()
          continuation = nil
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
          guard !didFinish else { return }
          didFinish = true
          continuation?.resume(throwing: error)
          continuation = nil
        }

        func webView(
          _ webView: WKWebView,
          didFailProvisionalNavigation navigation: WKNavigation!,
          withError error: Error
        ) {
          guard !didFinish else { return }
          didFinish = true
          continuation?.resume(throwing: error)
          continuation = nil
        }
      }

      let delegate = NavigationDelegate()
      objc_setAssociatedObject(
        self,
        &AssociatedKeys.navigationDelegateKey,
        delegate,
        .OBJC_ASSOCIATION_RETAIN_NONATOMIC
      )
      delegate.continuation = continuation
      navigationDelegate = delegate
      loadHTMLString("<html><body>ua</body></html>", baseURL: baseURL)
    }
  }

  func stringFromJavaScript(_ script: String) async throws -> String {
    try await withCheckedThrowingContinuation { continuation in
      evaluateJavaScript(script) { result, error in
        if let error {
          continuation.resume(throwing: error)
          return
        }
        guard let value = result as? String else {
          continuation.resume(throwing: NSError(domain: "DownloadContextUserAgentTests", code: 1))
          return
        }
        continuation.resume(returning: value)
      }
    }
  }
}

private enum AssociatedKeys {
  nonisolated(unsafe) static var navigationDelegateKey: UInt8 = 0
}