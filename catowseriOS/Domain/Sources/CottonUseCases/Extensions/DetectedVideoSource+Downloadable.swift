//
//  DetectedVideoSource+Downloadable.swift
//  CottonUseCases
//

import CottonNetworking
import CottonPlugins

extension DetectedVideoSource: Downloadable, VideoDurationProvidingDownloadable {
  public var qualityListingDurationSeconds: Double? { durationSeconds }
  public var hostname: String {
    pageURL?.host ?? url.host ?? "unknown_host"
  }
}