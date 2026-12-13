//
//  VideoQualityPreference.swift
//  CoreBrowser
//

import Foundation

/// Default video quality when the per-download picker is off.
public enum VideoQualityPreference: Int, CaseIterable, Sendable {
    case highest
    case lowest
}

extension VideoQualityPreference: CustomStringConvertible {
    public var description: String {
        switch self {
        case .highest:
            return NSLocalizedString("txt_video_quality_highest", comment: "Highest video quality menu option")
        case .lowest:
            return NSLocalizedString("txt_video_quality_lowest", comment: "Lowest video quality menu option")
        }
    }
}

extension VideoQualityPreference: Identifiable {
    public typealias ID = RawValue

    public var id: RawValue {
        rawValue
    }
}