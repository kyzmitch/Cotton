//
//  AVFoundationHLSVariantLister.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

@available(macOS 13, iOS 16, *)
public struct AVFoundationHLSVariantLister: HLSVariantListing {
  public init() {}

  public func listVariants(for request: HLSAssetDownloadRequest) async throws -> [HLSVariantDescriptor] {
    if !request.preloadedVariants.isEmpty {
      return request.preloadedVariants
    }
    let options = HLSAssetURLRequestContext.avURLAssetOptions(
      url: request.playlistURL,
      requestHeaders: request.requestHeaders
    )
    let asset = AVURLAsset(url: request.playlistURL, options: options)
    let variants = try await asset.load(.variants)
    return variants.enumerated().map { index, variant in
      mapVariant(variant, sourceVariantIndex: index)
    }
  }

  private func mapVariant(_ variant: AVAssetVariant, sourceVariantIndex: Int) -> HLSVariantDescriptor {
    let videoAttributes = variant.videoAttributes
    let hasVideo = videoAttributes != nil
    let presentationWidth = videoAttributes?.presentationSize.width ?? 0
    let presentationHeight = videoAttributes?.presentationSize.height ?? 0
    let frameRate: Double? = nil
    let codecs: String? = nil
    let isIFrameOnly = HLSVariantDescriptor.isIFrameOnlyVariant(
      codecs: codecs,
      hasVideo: hasVideo,
      width: presentationWidth,
      height: presentationHeight
    )
    let isDecodable = hasVideo
      ? presentationWidth > 0 && presentationHeight > 0 && !isIFrameOnly
      : true

    return HLSVariantDescriptor(
      sourceVariantIndex: sourceVariantIndex,
      presentationWidth: presentationWidth,
      presentationHeight: presentationHeight,
      peakBitRate: variant.peakBitRate,
      averageBitRate: variant.averageBitRate,
      frameRate: frameRate,
      codecs: codecs,
      hasVideo: hasVideo,
      isIFrameOnly: isIFrameOnly,
      isDecodable: isDecodable
    )
  }
}

extension HLSVariantDescriptor {
  static func isIFrameOnlyVariant(codecs: String?, hasVideo: Bool, width: Double, height: Double) -> Bool {
    guard hasVideo else { return false }
    if let codecs, codecs.lowercased().contains("iframe") {
      return true
    }
    return width <= 0 && height <= 0
  }
}
