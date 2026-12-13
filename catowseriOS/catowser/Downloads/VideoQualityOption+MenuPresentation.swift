//
//  VideoQualityOption+MenuPresentation.swift
//  catowser
//

import CoreBrowser
import CottonNetworking
import Foundation

extension VideoQualityOption {
    var menuTitle: String {
        if let height = resolution?.height, height > 0 {
            if let frameRate, frameRate > 30 {
                return String(
                    format: NSLocalizedString("txt_quality_menu_height_fps", comment: "Quality menu title with fps"),
                    height,
                    Int(frameRate.rounded())
                )
            }
            return String(
                format: NSLocalizedString("txt_quality_menu_height", comment: "Quality menu title"),
                height
            )
        }
        let kbps = peakBitRate.map { max($0 / 1000, 1) } ?? 0
        return String(
            format: NSLocalizedString("txt_quality_menu_bitrate", comment: "Quality menu title without resolution"),
            kbps
        )
    }

    func menuSubtitle(fitsFreeSpace: Bool) -> String? {
        var parts: [String] = []
        if let estimatedBytes {
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            let sizeText = formatter.string(fromByteCount: estimatedBytes)
            parts.append(
                String(
                    format: NSLocalizedString("txt_quality_menu_size_estimate", comment: "Approximate size in menu"),
                    sizeText
                )
            )
        }
        if let peakBitRate, peakBitRate > 0 {
            let mbps = Double(peakBitRate) / 1_000_000
            parts.append(
                String(format: NSLocalizedString("txt_quality_menu_bitrate_mbps", comment: "Bitrate in menu"), mbps)
            )
        }
        if !fitsFreeSpace {
            parts.append(NSLocalizedString("txt_quality_menu_not_enough_space", comment: "Quality option does not fit"))
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }
}

extension Array where Element == VideoQualityOption {
    func qualityRangeSubtitle(kindLabel: String) -> String? {
        let heights = compactMap(\.resolution?.height).filter { $0 > 0 }.sorted()
        if heights.count >= 2, let low = heights.first, let high = heights.last {
            return "\(kindLabel) · \(low)p–\(high)p"
        }
        if let only = heights.first {
            return "\(kindLabel) · \(only)p"
        }
        return nil
    }

    func defaultOption(for preference: VideoQualityPreference) -> VideoQualityOption? {
        guard !isEmpty else { return nil }
        switch preference {
        case .highest:
            return first
        case .lowest:
            return last
        }
    }
}