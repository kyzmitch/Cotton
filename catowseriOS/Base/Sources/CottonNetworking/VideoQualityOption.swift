//
//  VideoQualityOption.swift
//  CottonNetworking
//

import Foundation

public struct VideoQualityResolution: Equatable, Sendable {
  public let width: Int
  public let height: Int

  public init(width: Int, height: Int) {
    self.width = width
    self.height = height
  }
}

/// One selectable HLS rendition (Decision 13). Progressive sources never produce options.
public struct VideoQualityOption: Equatable, Sendable, Identifiable {
  public let id: String
  /// Index passed to the active HLS engine when starting a download.
  public let variantIndex: Int
  public let peakBitRate: Int?
  public let averageBitRate: Int?
  public let resolution: VideoQualityResolution?
  public let frameRate: Double?
  public let codecs: String?
  public let estimatedBytes: Int64?

  /// File-name suffix such as `_720p` or `_128k` (task 10.6).
  public var fileNameSuffix: String {
    if let height = resolution?.height, height > 0 {
      return "_\(height)p"
    }
    if let peakBitRate, peakBitRate > 0 {
      return "_\(peakBitRate / 1000)k"
    }
    return ""
  }

  public init(
    id: String,
    variantIndex: Int,
    peakBitRate: Int?,
    averageBitRate: Int?,
    resolution: VideoQualityResolution?,
    frameRate: Double?,
    codecs: String?,
    estimatedBytes: Int64?
  ) {
    self.id = id
    self.variantIndex = variantIndex
    self.peakBitRate = peakBitRate
    self.averageBitRate = averageBitRate
    self.resolution = resolution
    self.frameRate = frameRate
    self.codecs = codecs
    self.estimatedBytes = estimatedBytes
  }
}

public struct VideoQualityListingContext: Sendable {
  public let requestHeaders: [String: String]
  public let durationSeconds: Double?

  public init(requestHeaders: [String: String] = [:], durationSeconds: Double? = nil) {
    self.requestHeaders = requestHeaders
    self.durationSeconds = durationSeconds
  }
}

extension Array where Element == HLSVariantDescriptor {
  /// Builds normalized `VideoQualityOption` values (filters, merges, sorts highest first).
  public func videoQualityOptions(durationSeconds: Double?) -> [VideoQualityOption] {
    let videoCapable = filter { !$0.isIFrameOnly && $0.isDecodable }
    let withVideo = videoCapable.filter(\.hasVideo)
    let candidates = withVideo.isEmpty ? videoCapable.filter { !$0.hasVideo } : withVideo

    let mapped = candidates.map { descriptor in
      descriptor.makeVideoQualityOption(durationSeconds: durationSeconds)
    }
    return mapped.mergedEqualResolutionAndFrameRate().sorted { $0.sortKey > $1.sortKey }
  }

  public func option(matching preference: HLSVariantPreference, durationSeconds: Double?) -> VideoQualityOption? {
    let options = videoQualityOptions(durationSeconds: durationSeconds)
    guard !options.isEmpty else { return nil }
    switch preference {
    case .highest:
      return options.first
    case .lowest:
      return options.last
    }
  }
}

private extension HLSVariantDescriptor {
  func makeVideoQualityOption(durationSeconds: Double?) -> VideoQualityOption {
    let peak = peakBitRate.map { Int($0.rounded()) }
    let average = averageBitRate.map { Int($0.rounded()) }
    let resolution: VideoQualityResolution?
    if presentationWidth > 0, presentationHeight > 0 {
      resolution = VideoQualityResolution(
        width: Int(presentationWidth.rounded()),
        height: Int(presentationHeight.rounded())
      )
    } else {
      resolution = nil
    }
    let bitrateForEstimate = average ?? peak
    let estimatedBytes: Int64?
    if let durationSeconds, durationSeconds > 0, let bitrateForEstimate {
      estimatedBytes = Int64((Double(bitrateForEstimate) * durationSeconds / 8.0).rounded())
    } else {
      estimatedBytes = nil
    }
    return VideoQualityOption(
      id: "hls-variant-\(sourceVariantIndex)",
      variantIndex: sourceVariantIndex,
      peakBitRate: peak,
      averageBitRate: average,
      resolution: resolution,
      frameRate: frameRate,
      codecs: codecs,
      estimatedBytes: estimatedBytes
    )
  }
}

private extension VideoQualityOption {
  var sortKey: Double {
    let height = Double(resolution?.height ?? 0)
    if height > 0 {
      return height * 1_000_000 + Double(peakBitRate ?? 0)
    }
    return Double(peakBitRate ?? 0)
  }

  var mergeFrameRateKey: Double {
    (frameRate ?? 0).rounded(toPlaces: 3)
  }
}

private extension Array where Element == VideoQualityOption {
  func mergedEqualResolutionAndFrameRate() -> [VideoQualityOption] {
    var bestByKey: [String: VideoQualityOption] = [:]
    for option in self {
      let height = option.resolution?.height ?? -1
      let key = "\(height)-\(option.mergeFrameRateKey)"
      if let existing = bestByKey[key] {
        let existingRate = existing.peakBitRate ?? 0
        let candidateRate = option.peakBitRate ?? 0
        if candidateRate > existingRate {
          bestByKey[key] = option
        }
      } else {
        bestByKey[key] = option
      }
    }
    return Array(bestByKey.values)
  }
}

private extension Double {
  func rounded(toPlaces places: Int) -> Double {
    let factor = pow(10.0, Double(places))
    return (self * factor).rounded() / factor
  }
}
