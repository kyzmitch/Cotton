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
    public let inAppOnlyLabelKey: String?

    public init(
        title: String,
        kindBadge: String,
        durationText: String? = nil,
        isDownloadable: Bool,
        disabledReasonKey: String? = nil,
        inAppOnlyLabelKey: String? = nil
    ) {
        self.title = title
        self.kindBadge = kindBadge
        self.durationText = durationText
        self.isDownloadable = isDownloadable
        self.disabledReasonKey = disabledReasonKey
        self.inAppOnlyLabelKey = inAppOnlyLabelKey
    }
}

extension DetectedVideoSource {
    public func rowPresentation(
        listIndex: Int,
        allowHLSInAppPlayback: Bool = true
    ) -> VideoSourceRowPresentation {
        let titleText = "\(fileDescription)-\(listIndex + 1)"
        let badge = kind.localizedBadgeKey
        let durationText = durationSeconds.map(DetectedVideoSource.formatDuration)

        if let blocked = blockedRowPresentation(title: titleText, badge: badge, durationText: durationText) {
            return blocked
        }
        switch kind {
        case .blob:
            return blobRowPresentation(title: titleText, durationText: durationText)
        case .dash:
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: false,
                disabledReasonKey: "txt_video_not_downloadable_dash"
            )
        case .progressive:
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: true
            )
        case .hls:
            if !allowHLSInAppPlayback {
                return VideoSourceRowPresentation(
                    title: titleText,
                    kindBadge: badge,
                    durationText: durationText,
                    isDownloadable: false,
                    disabledReasonKey: "txt_hls_row_disabled_in_app_off"
                )
            }
            return VideoSourceRowPresentation(
                title: titleText,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: true,
                inAppOnlyLabelKey: "txt_plays_in_cotton_only"
            )
        }
    }

    private func blockedRowPresentation(
        title: String,
        badge: String,
        durationText: String?
    ) -> VideoSourceRowPresentation? {
        if isProtected {
            return VideoSourceRowPresentation(
                title: title,
                kindBadge: badge,
                durationText: durationText,
                isDownloadable: false,
                disabledReasonKey: "txt_video_not_downloadable_protected"
            )
        }
        if kind == .blob || url.scheme?.lowercased() == "blob" {
            return blobRowPresentation(title: title, durationText: durationText)
        }
        return nil
    }

    private func blobRowPresentation(title: String, durationText: String?) -> VideoSourceRowPresentation {
        VideoSourceRowPresentation(
            title: title,
            kindBadge: DetectedVideoSource.Kind.blob.localizedBadgeKey,
            durationText: durationText,
            isDownloadable: false,
            disabledReasonKey: "txt_video_not_downloadable_blob"
        )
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
