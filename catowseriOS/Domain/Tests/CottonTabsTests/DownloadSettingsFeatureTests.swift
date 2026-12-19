//
//  DownloadSettingsFeatureTests.swift
//  CottonTabsTests
//

import CoreBrowser
import FeatureFlags
import FeatureFlagsKit
import Foundation
import Testing

@Suite(.serialized)
struct DownloadSettingsFeatureTests {
    @Test func allowHLSInAppPlaybackDefaultsToOn() {
        #expect(AllowHLSInAppPlayback.defaultValue == true)
        #expect(AllowHLSInAppPlayback.storedBoolValue() == true)
    }

    @Test func askVideoQualityDefaultsToOn() {
        #expect(AskVideoQuality.defaultValue == true)
        #expect(AskVideoQuality.storedBoolValue() == true)
    }

    @Test func videoQualityPreferenceDefaultsToHighest() {
        let feature: ApplicationEnumFeature = .videoQualityPreference
        #expect(feature.defaultEnumValue == VideoQualityPreference.highest)
    }

    @Test func hlsDownloadEngineDefaultsToApple() {
        let feature: ApplicationEnumFeature = .hlsDownloadEngine
        #expect(feature.defaultEnumValue == HLSDownloadEngine.apple)
        #expect(HLSDownloadEngine.storedValue() == .apple)
    }

    @Test func hlsBuiltInRetryPolicyDefaultsToAutomatic() {
        let feature: ApplicationEnumFeature = .hlsBuiltInRetryPolicy
        #expect(feature.defaultEnumValue == HLSBuiltInRetryPolicy.automatic)
        #expect(HLSBuiltInRetryPolicy.storedValue() == .automatic)
    }

    @Test func downloadSettingsPersistThroughFeatureManager() async {
        await FeatureManager.shared.setFeature(.allowHLSInAppPlayback, value: false)
        let hlsOff = await FeatureManager.shared.boolValue(of: .allowHLSInAppPlayback)
        #expect(hlsOff == false)
        #expect(AllowHLSInAppPlayback.storedBoolValue() == false)

        await FeatureManager.shared.setFeature(.askVideoQuality, value: false)
        let askOff = await FeatureManager.shared.boolValue(of: .askVideoQuality)
        #expect(askOff == false)

        await FeatureManager.shared.setFeature(.videoQualityPreference, value: .lowest)
        let quality = await FeatureManager.shared.videoQualityPreferenceValue()
        #expect(quality == .lowest)

        await FeatureManager.shared.setFeature(.hlsDownloadEngine, value: .builtIn)
        let engine = await FeatureManager.shared.hlsDownloadEngineValue()
        #expect(engine == .builtIn)
        #expect(HLSDownloadEngine.storedValue() == .builtIn)

        await FeatureManager.shared.setFeature(.hlsBuiltInRetryPolicy, value: .ask)
        let retry = await FeatureManager.shared.hlsBuiltInRetryPolicyValue()
        #expect(retry == .ask)
        #expect(HLSBuiltInRetryPolicy.storedValue() == .ask)

        await FeatureManager.shared.setFeature(.allowHLSInAppPlayback, value: true)
        await FeatureManager.shared.setFeature(.askVideoQuality, value: true)
        await FeatureManager.shared.setFeature(.videoQualityPreference, value: .highest)
        await FeatureManager.shared.setFeature(.hlsDownloadEngine, value: .apple)
        await FeatureManager.shared.setFeature(.hlsBuiltInRetryPolicy, value: .automatic)
    }
}