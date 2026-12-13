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
  public let presentationWidth: Double
  public let presentationHeight: Double
  public let peakBitRate: Double?

  public init(presentationWidth: Double, presentationHeight: Double, peakBitRate: Double?) {
    self.presentationWidth = presentationWidth
    self.presentationHeight = presentationHeight
    self.peakBitRate = peakBitRate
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