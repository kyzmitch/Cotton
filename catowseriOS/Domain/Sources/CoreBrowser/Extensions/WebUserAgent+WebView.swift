//
//  WebUserAgent+WebView.swift
//  CoreBrowser
//

import WebKit
#if canImport(UIKit)
import UIKit
#endif

extension WebUserAgent {
  /// Builds a `WKWebView` the same way as `WebViewController.createWebView(with:)`.
  @MainActor
  public func makeWebView(
    idiom: WebUserInterfaceIdiom,
    osVersion: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
  ) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    let resolved = resolvedSettings(idiom: idiom, osVersion: osVersion)
    if let applicationName = resolved.applicationNameForUserAgent {
      configuration.applicationNameForUserAgent = applicationName
    }
    if let prefersDesktop = resolved.prefersDesktopContent {
      let webpagePreferences = WKWebpagePreferences()
      webpagePreferences.preferredContentMode = prefersDesktop ? .desktop : .mobile
      configuration.defaultWebpagePreferences = webpagePreferences
    }
    #if canImport(UIKit)
    let webView = WKWebView(
      frame: CGRect(x: 0, y: 0, width: 390, height: 844),
      configuration: configuration
    )
    #else
    let webView = WKWebView(frame: .zero, configuration: configuration)
    #endif
    if let customAgent = resolved.customUserAgent {
      webView.customUserAgent = customAgent
    }
    return webView
  }
}