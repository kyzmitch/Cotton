//
//  HLSDownloadSettingsStoredValue.swift
//  FeatureFlags
//

import CoreBrowser
import Foundation

extension HLSDownloadEngine {
    /// Synchronous read matching `LocalFeatureSource` enum key layout.
    public static func storedValue(defaults: UserDefaults = .standard) -> HLSDownloadEngine {
        storedEnum(key: "ios.downloads.hls_engine", defaultValue: .apple, defaults: defaults)
    }
}

extension HLSBuiltInRetryPolicy {
    /// Synchronous read matching `LocalFeatureSource` enum key layout.
    public static func storedValue(defaults: UserDefaults = .standard) -> HLSBuiltInRetryPolicy {
        storedEnum(key: "ios.downloads.hls_builtin_retry", defaultValue: .automatic, defaults: defaults)
    }
}

private func storedEnum<E: RawRepresentable>(
    key: String,
    defaultValue: E,
    defaults: UserDefaults
) -> E where E.RawValue == Int {
    let storageKey = "CottonPrefix-Enum" + key
    guard defaults.object(forKey: storageKey) != nil else {
        return defaultValue
    }
    return E(rawValue: defaults.integer(forKey: storageKey)) ?? defaultValue
}
