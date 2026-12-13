//
//  BasicFeature+StoredValue.swift
//  FeatureFlagsKit
//

import Foundation

extension BasicFeature where Value == Bool {
    /// Synchronous read from `UserDefaults`, matching `LocalFeatureSource` key layout.
    public static func storedBoolValue(defaults: UserDefaults = .standard) -> Bool {
        let storageKey = "CottonPrefix-Basic" + key
        guard defaults.object(forKey: storageKey) != nil else {
            return defaultValue
        }
        return defaults.bool(forKey: storageKey)
    }
}