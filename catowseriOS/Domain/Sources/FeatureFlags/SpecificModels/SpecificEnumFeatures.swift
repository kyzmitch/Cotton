//
//  SpecificEnumFeatures.swift
//  catowser
//
//  Created by Andrey Ermoshin on 26.02.2022.
//  Copyright © 2022 Cotton (former Catowser). All rights reserved.
//

import Foundation
import CoreBrowser
import FeatureFlagsKit
import CottonTabs

extension String {
    static let autoCompletionKey = "ios.browser.autocompletion.source"
    static let tabAddPositionKey = "ios.tab.add_position"
    static let tabDefaultContentKey = "ios.tab.default_content"
    static let browserAsyncApiKey = "ios.browser.async_api"
    static let observingApiKey = "ios.browser.observing_api"
    static let webUserAgentKey = "ios.browser.user_agent"
    static let videoQualityPreferenceKey = "ios.downloads.video_quality"
    static let hlsDownloadEngineKey = "ios.downloads.hls_engine"
    static let hlsBuiltInRetryPolicyKey = "ios.downloads.hls_builtin_retry"
}

/// Web auto-completion feature
public typealias WebAutoCompletionFeature = GenericEnumFeature<WebAutoCompletionSource>
/// Enum feature for tab add position
public typealias TabAddPositionFeature = GenericEnumFeature<AddedTabPosition>
/// Tab default content feature
public typealias TabContentFeature = GenericEnumFeature<CoreBrowser.Tab.ContentType>
/// App async API type feature
public typealias AppAsyncApiFeature = GenericEnumFeature<AsyncApiType>
/// Observing API type
public typealias ObservingApiFeature = GenericEnumFeature<ObservingApiType>
/// Web view User-Agent preset
public typealias WebUserAgentFeature = GenericEnumFeature<WebUserAgent>
/// Default video quality when the per-download picker is off
public typealias VideoQualityPreferenceFeature = GenericEnumFeature<VideoQualityPreference>
/// HLS download engine (Apple system downloader or Cotton built-in)
public typealias HLSDownloadEngineFeature = GenericEnumFeature<HLSDownloadEngine>
/// Built-in retry after an Apple HLS download fails
public typealias HLSBuiltInRetryPolicyFeature = GenericEnumFeature<HLSBuiltInRetryPolicy>

/// Enum features holder.
///
/// Now it needs to be public to extend it in the ViewsBase in Presentation for ui framework type
public enum EnumFeaturesHolder {
    static let webAutoCompletionSource = WebAutoCompletionFeature(.autoCompletionKey)
    static let tabAddPosition = TabAddPositionFeature(.tabAddPositionKey)
    static let tabDefaultContent = TabContentFeature(.tabDefaultContentKey)
    static let selectedAppAsyncApi = AppAsyncApiFeature(.browserAsyncApiKey)
    static let observingApiKey = ObservingApiFeature(.observingApiKey)
    static let webUserAgent = WebUserAgentFeature(.webUserAgentKey)
    static let videoQualityPreference = VideoQualityPreferenceFeature(.videoQualityPreferenceKey)
    static let hlsDownloadEngine = HLSDownloadEngineFeature(.hlsDownloadEngineKey)
    static let hlsBuiltInRetryPolicy = HLSBuiltInRetryPolicyFeature(.hlsBuiltInRetryPolicyKey)
}

extension GenericEnumFeature where E == AsyncApiType {
    var defaultEnumValue: AsyncApiType {
        if #available(iOS 15.0, *) {
            #if swift(>=5.5)
            return .asyncAwait
            #else
            return .combine
            #endif
        } else {
            return .combine
        }
    }
}

extension GenericEnumFeature where E == ObservingApiType {
    var defaultEnumValue: ObservingApiType {
        if #available(iOS 17.0, *) {
            return .observerDesignPattern
        } else {
            return .observerDesignPattern
        }
    }
}

extension GenericEnumFeature where E == WebUserAgent {
    var defaultEnumValue: WebUserAgent {
        .safariThisDevice
    }
}

extension GenericEnumFeature where E == VideoQualityPreference {
    var defaultEnumValue: VideoQualityPreference {
        .highest
    }
}

extension GenericEnumFeature where E == HLSDownloadEngine {
    var defaultEnumValue: HLSDownloadEngine {
        .apple
    }
}

extension GenericEnumFeature where E == HLSBuiltInRetryPolicy {
    var defaultEnumValue: HLSBuiltInRetryPolicy {
        .automatic
    }
}
