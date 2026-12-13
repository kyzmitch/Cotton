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
    return variants.map { variant in
      if let attributes = variant.videoAttributes {
        return HLSVariantDescriptor(
          presentationWidth: attributes.presentationSize.width,
          presentationHeight: attributes.presentationSize.height,
          peakBitRate: variant.peakBitRate
        )
      }
      return HLSVariantDescriptor(
        presentationWidth: 0,
        presentationHeight: 0,
        peakBitRate: variant.peakBitRate
      )
    }
  }
}