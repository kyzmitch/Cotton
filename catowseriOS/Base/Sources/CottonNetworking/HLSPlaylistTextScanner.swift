//
//  HLSPlaylistTextScanner.swift
//  CottonNetworking
//

import Foundation

public enum HLSPlaylistTextScanner {
  public static func scan(_ playlistText: String) -> HLSDownloadRefusal? {
    let upper = playlistText.uppercased()
    if upper.contains("METHOD=SAMPLE-AES") {
      return .sampleAES
    }
    if playlistText.lowercased().contains("skd://") {
      return .fairPlayKey
    }
    if !upper.contains("#EXT-X-ENDLIST") {
      return .livePlaylist
    }
    return nil
  }
}
