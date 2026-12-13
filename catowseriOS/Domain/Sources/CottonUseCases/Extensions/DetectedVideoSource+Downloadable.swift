//
//  DetectedVideoSource+Downloadable.swift
//  CottonUseCases
//

import CottonNetworking
import CottonPlugins

extension DetectedVideoSource: Downloadable, VideoDurationProvidingDownloadable, HLSProtectionFlagProviding {
  public var qualityListingDurationSeconds: Double? { durationSeconds }
  public var sourceMarkedProtected: Bool { isProtected }
  public var hostname: String {
    pageURL?.host ?? url.host ?? "unknown_host"
  }
}
