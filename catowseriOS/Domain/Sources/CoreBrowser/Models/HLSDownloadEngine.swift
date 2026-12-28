//
//  HLSDownloadEngine.swift
//  CoreBrowser
//

import Foundation

/// HLS download engine chosen in the Downloads menu (persisted as `ios.downloads.hls_engine`).
public enum HLSDownloadEngine: Int, CaseIterable, Sendable {
    case apple
    case builtIn
}

extension HLSDownloadEngine: CustomStringConvertible {
    public var description: String {
        switch self {
        case .apple:
            return NSLocalizedString(
                "txt_hls_engine_apple",
                comment: "Apple system HLS downloader menu option"
            )
        case .builtIn:
            return NSLocalizedString(
                "txt_hls_engine_builtin",
                comment: "Built-in experimental HLS downloader menu option"
            )
        }
    }
}

extension HLSDownloadEngine: Identifiable {
    public typealias ID = RawValue

    public var id: RawValue {
        rawValue
    }
}
