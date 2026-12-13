//
//  WebUserAgent.swift
//  CoreBrowser
//
//  Web view User-Agent menu presets (design Decision 15).
//

import Foundation

/// Device class for Safari suffix selection (iPhone vs iPad).
public enum WebUserInterfaceIdiom: Sendable {
    case phone
    case pad
}

/// App-menu User-Agent preset (persisted as `ApplicationEnumFeature`, key `ios.browser.user_agent`).
public enum WebUserAgent: Int, CaseIterable, Sendable {
    case safariThisDevice = 0
    case webKitDefault = 1
    case safariDesktopSites = 2
    case chromeAndroid = 3
    case chromeWindows = 4
    case edgeWindows = 5
    case firefoxWindows = 6

    /// Values applied when building a `WKWebViewConfiguration` / `WKWebView`.
    public struct ResolvedSettings: Sendable, Equatable {
        public let applicationNameForUserAgent: String?
        public let customUserAgent: String?
        /// `true` desktop, `false` mobile, `nil` leave WebKit default content mode unchanged.
        public let prefersDesktopContent: Bool?

        public init(
            applicationNameForUserAgent: String?,
            customUserAgent: String?,
            prefersDesktopContent: Bool?
        ) {
            self.applicationNameForUserAgent = applicationNameForUserAgent
            self.customUserAgent = customUserAgent
            self.prefersDesktopContent = prefersDesktopContent
        }
    }

    /// Safari `Version/<v>` token from the OS version (patch omitted when zero).
    public static func safariVersionToken(from version: OperatingSystemVersion) -> String {
        let major = version.majorVersion
        let minor = version.minorVersion
        let patch = version.patchVersion
        if patch == 0 {
            return "\(major).\(minor)"
        }
        return "\(major).\(minor).\(patch)"
    }

    /// Suffix appended to WebKit's platform part via `applicationNameForUserAgent`.
    public static func safariApplicationNameSuffix(
        idiom: WebUserInterfaceIdiom,
        version: OperatingSystemVersion
    ) -> String {
        let versionToken = safariVersionToken(from: version)
        switch idiom {
        case .phone:
            return "Version/\(versionToken) Mobile/15E148 Safari/604.1"
        case .pad:
            return "Version/\(versionToken) Safari/605.1.15"
        }
    }

    public func resolvedSettings(
        idiom: WebUserInterfaceIdiom,
        osVersion: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> ResolvedSettings {
        switch self {
        case .safariThisDevice:
            return ResolvedSettings(
                applicationNameForUserAgent: Self.safariApplicationNameSuffix(idiom: idiom, version: osVersion),
                customUserAgent: nil,
                prefersDesktopContent: nil
            )
        case .webKitDefault:
            return ResolvedSettings(
                applicationNameForUserAgent: nil,
                customUserAgent: nil,
                prefersDesktopContent: nil
            )
        case .safariDesktopSites:
            return ResolvedSettings(
                applicationNameForUserAgent: Self.safariApplicationNameSuffix(idiom: .pad, version: osVersion),
                customUserAgent: nil,
                prefersDesktopContent: true
            )
        case .chromeAndroid:
            return ResolvedSettings(
                applicationNameForUserAgent: nil,
                customUserAgent: WebUserAgentPresets.chromeAndroid,
                prefersDesktopContent: false
            )
        case .chromeWindows:
            return ResolvedSettings(
                applicationNameForUserAgent: nil,
                customUserAgent: WebUserAgentPresets.chromeWindows,
                prefersDesktopContent: true
            )
        case .edgeWindows:
            return ResolvedSettings(
                applicationNameForUserAgent: nil,
                customUserAgent: WebUserAgentPresets.edgeWindows,
                prefersDesktopContent: true
            )
        case .firefoxWindows:
            return ResolvedSettings(
                applicationNameForUserAgent: nil,
                customUserAgent: WebUserAgentPresets.firefoxWindows,
                prefersDesktopContent: true
            )
        }
    }
}