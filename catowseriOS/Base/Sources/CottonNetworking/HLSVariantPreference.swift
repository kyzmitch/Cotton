//
//  HLSVariantPreference.swift
//  CottonNetworking
//

import Foundation

/// Chooses a master-playlist rendition until task 10 adds `VideoQualityOption`.
public enum HLSVariantPreference: String, Sendable, Equatable {
  case highest
  case lowest
}

/// Summary of an HLS variant for selection without exposing AVFoundation types outside tests/production glue.
public struct HLSVariantDescriptor: Sendable, Equatable {
  public let sourceVariantIndex: Int
  public let presentationWidth: Double
  public let presentationHeight: Double
  public let peakBitRate: Double?
  public let averageBitRate: Double?
  public let frameRate: Double?
  public let codecs: String?
  public let hasVideo: Bool
  public let isIFrameOnly: Bool
  public let isDecodable: Bool

  public init(
    sourceVariantIndex: Int,
    presentationWidth: Double,
    presentationHeight: Double,
    peakBitRate: Double?,
    averageBitRate: Double? = nil,
    frameRate: Double? = nil,
    codecs: String? = nil,
    hasVideo: Bool = true,
    isIFrameOnly: Bool = false,
    isDecodable: Bool = true
  ) {
    self.sourceVariantIndex = sourceVariantIndex
    self.presentationWidth = presentationWidth
    self.presentationHeight = presentationHeight
    self.peakBitRate = peakBitRate
    self.averageBitRate = averageBitRate
    self.frameRate = frameRate
    self.codecs = codecs
    self.hasVideo = hasVideo
    self.isIFrameOnly = isIFrameOnly
    self.isDecodable = isDecodable
  }

  var sortScore: Double {
    let area = presentationWidth * presentationHeight
    if area > 0 { return area }
    return peakBitRate ?? 0
  }
}

public enum HLSVariantPicker {
  public static func chosenIndex(
    in variants: [HLSVariantDescriptor],
    preference: HLSVariantPreference
  ) -> Int? {
    guard !variants.isEmpty else { return nil }
    switch preference {
    case .highest:
      return variants.enumerated().max { $0.element.sortScore < $1.element.sortScore }?.offset
    case .lowest:
      return variants.enumerated().min { $0.element.sortScore < $1.element.sortScore }?.offset
    }
  }
}
