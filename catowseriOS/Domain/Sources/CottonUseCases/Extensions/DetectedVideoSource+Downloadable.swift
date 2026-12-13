//
//  DetectedVideoSource+Downloadable.swift
//  CottonUseCases
//

import CottonNetworking
import CottonPlugins

extension DetectedVideoSource: Downloadable {
  public var hostname: String {
    pageURL?.host ?? url.host ?? "unknown_host"
  }
}