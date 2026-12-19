//
//  SpecificApplicationEnumFeatures.swift
//  catowser
//
//  Created by Andrey Ermoshin on 26.02.2022.
//  Copyright © 2022 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import FeatureFlagsKit

extension ApplicationEnumFeature {
    /// Tab add position feature
    public static var tabAddPosition: ApplicationEnumFeature<TabAddPositionFeature> {
        return ApplicationEnumFeature<TabAddPositionFeature>(feature: EnumFeaturesHolder.tabAddPosition)
    }
    /// Tab default content feature
    public static var tabDefaultContent: ApplicationEnumFeature<TabContentFeature> {
        return ApplicationEnumFeature<TabContentFeature>(feature: EnumFeaturesHolder.tabDefaultContent)
    }
    /// App default async API
    public static var appDefaultAsyncApi: ApplicationEnumFeature<AppAsyncApiFeature> {
        return ApplicationEnumFeature<AppAsyncApiFeature>(feature: EnumFeaturesHolder.selectedAppAsyncApi)
    }
    /// Web auto-completion source
    public static var webAutoCompletionSource: ApplicationEnumFeature<WebAutoCompletionFeature> {
        return ApplicationEnumFeature<WebAutoCompletionFeature>(feature: EnumFeaturesHolder.webAutoCompletionSource)
    }
    /// Observing API type
    public static var observingApi: ApplicationEnumFeature<ObservingApiFeature> {
        return ApplicationEnumFeature<ObservingApiFeature>(feature: EnumFeaturesHolder.observingApiKey)
    }
    /// Web view User-Agent preset
    public static var webUserAgent: ApplicationEnumFeature<WebUserAgentFeature> {
        return ApplicationEnumFeature<WebUserAgentFeature>(feature: EnumFeaturesHolder.webUserAgent)
    }
    /// Default video quality preference
    public static var videoQualityPreference: ApplicationEnumFeature<VideoQualityPreferenceFeature> {
        return ApplicationEnumFeature<VideoQualityPreferenceFeature>(feature: EnumFeaturesHolder.videoQualityPreference)
    }
    /// HLS download engine
    public static var hlsDownloadEngine: ApplicationEnumFeature<HLSDownloadEngineFeature> {
        return ApplicationEnumFeature<HLSDownloadEngineFeature>(feature: EnumFeaturesHolder.hlsDownloadEngine)
    }
    /// Built-in retry policy after an Apple HLS failure
    public static var hlsBuiltInRetryPolicy: ApplicationEnumFeature<HLSBuiltInRetryPolicyFeature> {
        return ApplicationEnumFeature<HLSBuiltInRetryPolicyFeature>(feature: EnumFeaturesHolder.hlsBuiltInRetryPolicy)
    }
}
