//
//  DownloadContextCookieTests.swift
//  CottonTabsTests
//

import CoreBrowser
import Foundation
import Testing
import WebKit

@MainActor
@Suite(.serialized)
struct DownloadContextCookieTests {
  @Test
  func forwardsCookiesTheStoreHoldsForTheTargetURL() async throws {
    let webView = makeWebView()
    try await setCookie(
      name: "session",
      value: "ok",
      domain: "cdn.example.com",
      path: "/",
      in: webView
    )

    let headers = await headers(
      from: webView,
      mediaURL: try #require(URL(string: "https://cdn.example.com/video.mp4")),
      pageURL: try #require(URL(string: "https://example.com/watch"))
    )
    #expect(headers["Cookie"] == "session=ok")
  }

  @Test
  func doesNotSendCookiesToLookalikeOrUnrelatedDomains() async throws {
    let webView = makeWebView()
    try await setCookie(
      name: "session",
      value: "abc",
      domain: "example.com",
      path: "/",
      in: webView
    )

    let pageURL = try #require(URL(string: "https://news.example/"))
    let lookalike = await headers(
      from: webView,
      mediaURL: try #require(URL(string: "https://notexample.com/video.mp4")),
      pageURL: pageURL
    )
    let hyphenated = await headers(
      from: webView,
      mediaURL: try #require(URL(string: "https://evil-example.com/video.mp4")),
      pageURL: pageURL
    )
    #expect(lookalike["Cookie"] == nil)
    #expect(hyphenated["Cookie"] == nil)
  }

  @Test
  func doesNotSendCookiesForAMismatchedPath() async throws {
    let webView = makeWebView()
    try await setCookie(
      name: "secret",
      value: "leak",
      domain: "news.example",
      path: "/admin",
      in: webView
    )

    let headers = await headers(
      from: webView,
      mediaURL: try #require(URL(string: "https://news.example/")),
      pageURL: try #require(URL(string: "https://news.example/"))
    )
    #expect(headers["Cookie"] == nil)
  }

  @Test
  func doesNotSendExpiredCookies() async throws {
    let webView = makeWebView()
    try await setCookie(
      name: "session",
      value: "stale",
      domain: "cdn.example.com",
      path: "/",
      expires: Date.distantPast,
      in: webView
    )

    let headers = await headers(
      from: webView,
      mediaURL: try #require(URL(string: "https://cdn.example.com/video.mp4")),
      pageURL: try #require(URL(string: "https://example.com/watch"))
    )
    #expect(headers["Cookie"] == nil)
  }

  private func makeWebView() -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    return WKWebView(frame: .zero, configuration: configuration)
  }

  private func setCookie(
    name: String,
    value: String,
    domain: String,
    path: String,
    expires: Date? = nil,
    in webView: WKWebView
  ) async throws {
    var properties: [HTTPCookiePropertyKey: Any] = [
      .name: name,
      .value: value,
      .domain: domain,
      .path: path
    ]
    if let expires {
      properties[.expires] = expires
    }
    let cookie = try #require(HTTPCookie(properties: properties))
    await webView.configuration.websiteDataStore.httpCookieStore.setCookie(cookie)
  }

  private func headers(
    from webView: WKWebView,
    mediaURL: URL,
    pageURL: URL
  ) async -> [String: String] {
    let provider = WebViewDownloadContextProvider()
    provider.attach(webView: webView)
    return await provider.requestHeaders(forMediaURL: mediaURL, pageURL: pageURL)
  }
}
