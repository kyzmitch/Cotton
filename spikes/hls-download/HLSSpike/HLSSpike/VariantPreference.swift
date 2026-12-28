import AVFoundation
import Foundation

enum VariantPreference: String, CaseIterable, Identifiable {
    case lowest
    case highest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lowest:
            return "Lowest"
        case .highest:
            return "Highest"
        }
    }

    func pickVariant(from variants: [AVAssetVariant]) -> AVAssetVariant? {
        guard !variants.isEmpty else { return nil }
        let scored: [(AVAssetVariant, Double)] = variants.map { variant in
            if let attributes = variant.videoAttributes {
                let size = attributes.presentationSize
                return (variant, size.width * size.height)
            }
            return (variant, variant.peakBitRate ?? 0)
        }
        switch self {
        case .lowest:
            return scored.min(by: { $0.1 < $1.1 })?.0 ?? variants.first
        case .highest:
            return scored.max(by: { $0.1 < $1.1 })?.0 ?? variants.first
        }
    }

    func describeVariant(_ variant: AVAssetVariant?) -> String {
        guard let variant else { return "default" }
        if let attributes = variant.videoAttributes {
            let width = Int(attributes.presentationSize.width.rounded())
            let height = Int(attributes.presentationSize.height.rounded())
            let bitrate = variant.peakBitRate ?? 0
            return String(format: "%@ %dx%d %.0fbps", label, width, height, bitrate)
        }
        if let bitrate = variant.peakBitRate {
            return String(format: "%@ %.0fbps", label, bitrate)
        }
        return label
    }
}