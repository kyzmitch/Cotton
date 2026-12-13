//
//  WebUserAgentTests.swift
//  CottonTabsTests
//

import CoreBrowser
import FeatureFlags
import FeatureFlagsKit
import Foundation
import Testing

struct WebUserAgentTests {
    @Test func safariVersionOmitsZeroPatch() {
        let version = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)
        #expect(WebUserAgent.safariVersionToken(from: version) == "27.0")
    }

    @Test func safariVersionIncludesPatch() {
        let version = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 1)
        #expect(WebUserAgent.safariVersionToken(from: version) == "27.0.1")
    }

    @Test func safariThisDeviceOnIPhone() {
        let ios27 = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 1)
        let resolved = WebUserAgent.safariThisDevice.resolvedSettings(idiom: .phone, osVersion: ios27)
        #expect(resolved.applicationNameForUserAgent == "Version/27.0.1 Mobile/15E148 Safari/604.1")
        #expect(resolved.customUserAgent == nil)
        #expect(resolved.prefersDesktopContent == nil)
    }

    @Test func safariThisDeviceOnIPad() {
        let ios27 = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)
        let resolved = WebUserAgent.safariThisDevice.resolvedSettings(idiom: .pad, osVersion: ios27)
        #expect(resolved.applicationNameForUserAgent == "Version/27.0 Safari/605.1.15")
    }

    @Test func webKitDefaultClearsAllFields() {
        let resolved = WebUserAgent.webKitDefault.resolvedSettings(idiom: .phone)
        #expect(resolved == WebUserAgent.ResolvedSettings(
            applicationNameForUserAgent: nil,
            customUserAgent: nil,
            prefersDesktopContent: nil
        ))
    }

    @Test func safariDesktopSitesUsesDesktopSuffix() {
        let ios18 = OperatingSystemVersion(majorVersion: 18, minorVersion: 2, patchVersion: 0)
        let resolved = WebUserAgent.safariDesktopSites.resolvedSettings(idiom: .phone, osVersion: ios18)
        #expect(resolved.applicationNameForUserAgent == "Version/18.2 Safari/605.1.15")
        #expect(resolved.prefersDesktopContent == true)
        #expect(resolved.customUserAgent == nil)
    }

    @Test func chromeWindowsUsesPresetAndDesktop() {
        let resolved = WebUserAgent.chromeWindows.resolvedSettings(idiom: .phone)
        #expect(resolved.customUserAgent == WebUserAgentPresets.chromeWindows)
        #expect(resolved.prefersDesktopContent == true)
        #expect(resolved.applicationNameForUserAgent == nil)
    }

    @Test func defaultEnumValueIsSafariThisDevice() {
        let feature: ApplicationEnumFeature = .webUserAgent
        #expect(feature.defaultEnumValue == WebUserAgent.safariThisDevice)
    }

    @Test func persistsThroughFeatureManager() async {
        let feature: ApplicationEnumFeature = .webUserAgent
        await FeatureManager.shared.setFeature(feature, value: WebUserAgent.firefoxWindows)
        let saved = await FeatureManager.shared.webUserAgentValue()
        #expect(saved == .firefoxWindows)
        await FeatureManager.shared.setFeature(feature, value: WebUserAgent.safariThisDevice)
        let reset = await FeatureManager.shared.webUserAgentValue()
        #expect(reset == .safariThisDevice)
    }
}