//
//  VideoSourceRowPresentation.swift
//  CottonPlugins
//

import Foundation

public struct VideoSourceRowPresentation: Equatable, Sendable {
    public let title: String
    public let kindBadge: String
    public let durationText: String?
    public let isDownloadable: Bool
    public let disabledReasonKey: String?

    public init(
        title: String,
        kindBadge: String,
        durationText: String? = nil,
        isDownloadable: Bool,
        disabledReasonKey: String? = nil
    ) {
        self.title = title
        self.kindBadge = kindBadge
        self.durationText = durationText
        self.isDownloadable = isDownloadable
        self.disabledReasonKey = disabledReasonKey
    }
}

extension DetectedVideoSource {
    public func rowPresentation(listIndex: Int) -> VideoSourceRowPresentation {
        let titleText = "\(fileDescription)-\(listIndex + 1)"
        let badge = kind.localizedBadgeKey
        let durationText = durationSeconds.map(DetectedVideoSource.formatDuration)

        if isProtected {
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: false,
                disabledReasonKey: "txt_video_not_downloadable_protected"
            )
        }
        switch kind {
        case .blob:
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: false,
                disabledReasonKey: "txt_video_not_downloadable_blob"
            )
        case .dash:
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: false,
                disabledReasonKey: "txt_video_not_downloadable_dash"
            )
        case .progressive, .hls:
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: true
            )
        }
    }

    private static func formatDuration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else {
            return ""
        }
        let total = Int(seconds.rounded())
        let minutes = total / 60
        let remainder = total % 60
        return String(format: "%d:%02d", minutes, remainder)
    }
}

extension DetectedVideoSource.Kind {
    var localizedBadgeKey: String {
        switch self {
        case .progressive:
            return "txt_kind_mp4"
        case .hls:
            return "txt_kind_hls"
        case .dash:
            return "txt_kind_dash"
        case .blob:
            return "txt_kind_blob"
        }
    }
}