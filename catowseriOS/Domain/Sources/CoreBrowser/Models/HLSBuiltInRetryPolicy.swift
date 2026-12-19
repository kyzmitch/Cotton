//
//  HLSBuiltInRetryPolicy.swift
//  CoreBrowser
//

import Foundation

/// What Cotton does after an Apple HLS download fails (persisted as `ios.downloads.hls_builtin_retry`).
public enum HLSBuiltInRetryPolicy: Int, CaseIterable, Sendable {
    case automatic
    case ask
}

extension HLSBuiltInRetryPolicy: CustomStringConvertible {
    public var description: String {
        switch self {
        case .automatic:
            return NSLocalizedString(
                "txt_hls_builtin_retry_automatic",
                comment: "Start the built-in HLS downloader automatically after an Apple failure"
            )
        case .ask:
            return NSLocalizedString(
                "txt_hls_builtin_retry_ask",
                comment: "Ask before starting the built-in HLS downloader after an Apple failure"
            )
        }
    }
}

extension HLSBuiltInRetryPolicy: Identifiable {
    public typealias ID = RawValue

    public var id: RawValue {
        rawValue
    }
}
