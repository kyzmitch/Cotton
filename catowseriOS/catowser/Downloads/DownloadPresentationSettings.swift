//
//  DownloadPresentationSettings.swift
//  catowser
//

import CoreBrowser
import FeatureFlags
import FeatureFlagsKit
import Foundation

/// Settings read when configuring a download row or handling a tap (task 10.5).
@MainActor
protocol DownloadPresentationSettingsReading: AnyObject {
    func askVideoQualityEnabled() async -> Bool
    func videoQualityPreference() async -> VideoQualityPreference
    func allowHLSInAppPlayback() async -> Bool
    func hlsDownloadEngine() async -> HLSDownloadEngine
    func hlsBuiltInRetryPolicy() async -> HLSBuiltInRetryPolicy
}

@MainActor
final class FeatureManagerDownloadSettings: DownloadPresentationSettingsReading {
    static let shared = FeatureManagerDownloadSettings()

    func askVideoQualityEnabled() async -> Bool {
        await FeatureManager.shared.boolValue(of: .askVideoQuality)
    }

    func videoQualityPreference() async -> VideoQualityPreference {
        await FeatureManager.shared.videoQualityPreferenceValue()
    }

    func allowHLSInAppPlayback() async -> Bool {
        await FeatureManager.shared.boolValue(of: .allowHLSInAppPlayback)
    }

    func hlsDownloadEngine() async -> HLSDownloadEngine {
        await FeatureManager.shared.hlsDownloadEngineValue()
    }

    func hlsBuiltInRetryPolicy() async -> HLSBuiltInRetryPolicy {
        await FeatureManager.shared.hlsBuiltInRetryPolicyValue()
    }
}