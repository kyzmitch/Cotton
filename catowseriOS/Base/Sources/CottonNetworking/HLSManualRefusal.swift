//
//  HLSManualRefusal.swift
//  CottonNetworking
//

import Foundation

/// Built-in engine refusals reuse the Apple-engine cases and messages.
public enum HLSManualRefusal {
  public static func evaluate(
    playlistText: String,
    parsed: HLSParsedPlaylist,
    sourceMarkedProtected: Bool
  ) -> HLSDownloadRefusal? {
    if sourceMarkedProtected {
      return .sourceMarkedProtected
    }
    if playlistText.uppercased().contains("METHOD=SAMPLE-AES") {
      return .sampleAES
    }
    if playlistText.lowercased().contains("skd://") {
      return .fairPlayKey
    }
    switch parsed {
    case .master(let master):
      if master.sessionKeys.contains(where: { $0.method == .sampleAES }) {
        return .sampleAES
      }
      if master.sessionKeys.contains(where: { $0.uri?.scheme?.lowercased() == "skd" }) {
        return .fairPlayKey
      }
      return nil
    case .media(let media):
      if !media.hasEndList {
        return .livePlaylist
      }
      if media.segments.contains(where: { $0.key?.method == .sampleAES }) {
        return .sampleAES
      }
      if media.segments.contains(where: { $0.key?.uri?.scheme?.lowercased() == "skd" }) {
        return .fairPlayKey
      }
      return nil
    }
  }
}
