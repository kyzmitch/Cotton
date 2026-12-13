//
//  WebUserAgentPresets.swift
//  CoreBrowser
//
//  Reduced user-agent strings for non-Safari presets (design Decision 15).
//  Last reviewed: 2026-12-13 — refresh when preparing a release (see docs/web-user-agent-presets.md).
//

import Foundation

/// Third-party browser identity strings (major version only in reduced UA format).
public enum WebUserAgentPresets: Sendable {
    /// Chrome on Android (mobile layout).
    public static let chromeAndroid =
        "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Mobile Safari/537.36"
    /// Chrome on Windows (desktop layout).
    public static let chromeWindows =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36"
    /// Edge on Windows (desktop layout).
    public static let edgeWindows =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36 Edg/156.0.0.0"
    /// Firefox on Windows (desktop layout).
    public static let firefoxWindows =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:159.0) Gecko/20100101 Firefox/159.0"

    /// Date the preset major versions were last checked against vendor UA strings.
    public static let lastReviewed = "2026-12-13"
}