//
//  SiteSettings+Extensions.swift
//  CoreBrowser
//
//  Created by Andrei Ermoshin on 6/2/20.
//  Copyright © 2020 Cotton (former Catowser). All rights reserved.
//

import WebKit
import CottonBase
#if canImport(UIKit)
import UIKit
#endif

extension Site.Settings {
    private static var currentUserInterfaceIdiom: WebUserInterfaceIdiom {
        #if canImport(UIKit)
        return UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
        #else
        return .phone
        #endif
    }

    /// This will be ignored for old WebViews because it can't be changed for existing WebView without recration.
    /// It has to be main actor because `WKWebViewConfiguration` uses it.
    @MainActor public var webViewConfig: WKWebViewConfiguration {
        webViewConfig(applying: .safariThisDevice)
    }

    /// Builds configuration for a site tab, applying the global User-Agent preset.
    @MainActor public func webViewConfig(applying userAgent: WebUserAgent) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        if #available(iOS 14, *) {
            let preferences = WKWebpagePreferences()
            preferences.allowsContentJavaScript = isJSEnabled
            configuration.defaultWebpagePreferences = preferences
        } else {
            configuration.preferences.javaScriptEnabled = isJSEnabled
        }
        configuration.processPool = WKProcessPool()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = !blockPopups
        #if os(iOS)
        // We do this to go against the configuration of the <meta name="viewport">
        // tag to behave the same way as Safari :-(
        configuration.ignoresViewportScaleLimits = true
        #endif
        if isPrivate {
            configuration.websiteDataStore = WKWebsiteDataStore.nonPersistent()
        }

        let resolved = userAgent.resolvedSettings(idiom: Self.currentUserInterfaceIdiom)
        if let applicationName = resolved.applicationNameForUserAgent {
            configuration.applicationNameForUserAgent = applicationName
        }
        if let prefersDesktop = resolved.prefersDesktopContent {
            let webpagePreferences = configuration.defaultWebpagePreferences ?? WKWebpagePreferences()
            webpagePreferences.preferredContentMode = prefersDesktop ? .desktop : .mobile
            configuration.defaultWebpagePreferences = webpagePreferences
        }

        return configuration
    }
}
