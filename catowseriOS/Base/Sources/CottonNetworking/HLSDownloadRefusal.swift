//
//  HLSDownloadRefusal.swift
//  CottonNetworking
//

import Foundation

public enum HLSDownloadRefusal: Equatable, Sendable {
  case livePlaylist
  case sampleAES
  case fairPlayKey
  case drmProtected
  case sourceMarkedProtected
}

public protocol HLSProtectionFlagProviding {
  var sourceMarkedProtected: Bool { get }
}

public enum HLSDownloadMessages {
  public static let refusalLive = localized(
    "hls.refusal.live",
    defaultValue: "This HLS stream is live and cannot be saved for offline playback."
  )
  public static let refusalSampleAES = localized(
    "hls.refusal.sample_aes",
    defaultValue: "This video uses SAMPLE-AES encryption, which Cotton cannot download offline."
  )
  public static let refusalFairPlay = localized(
    "hls.refusal.fairplay",
    defaultValue: "This video uses FairPlay (skd://) DRM and cannot be downloaded offline."
  )
  public static let refusalDRM = localized(
    "hls.refusal.drm",
    defaultValue: "This video is DRM-protected and cannot be downloaded offline."
  )
  public static let refusalSourceProtected = localized(
    "hls.refusal.protected_flag",
    defaultValue: "This page marks the video as protected and it cannot be downloaded."
  )
  public static let failureRefererHint = localized(
    "hls.failure.referer_hint",
    defaultValue: " The server may accept requests only from its own pages (Referer could not be sent)."
  )
  public static let assemblyUnsupported = localized(
    "hls.failure.assembly_unsupported",
    defaultValue: "This HLS video uses a format the built-in downloader cannot assemble."
  )

  private static func localized(_ key: String, defaultValue: String) -> String {
    NSLocalizedString(key, bundle: .module, value: defaultValue, comment: "")
  }

  public static func message(for refusal: HLSDownloadRefusal) -> String {
    switch refusal {
    case .livePlaylist:
      return refusalLive
    case .sampleAES:
      return refusalSampleAES
    case .fairPlayKey:
      return refusalFairPlay
    case .drmProtected:
      return refusalDRM
    case .sourceMarkedProtected:
      return refusalSourceProtected
    }
  }
}
