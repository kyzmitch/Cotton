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
    // `#EXT-X-ENDLIST` is a media-playlist tag. Master playlists never carry it.
    if playlistText.containsHLSMasterPlaylistTags {
      return nil
    }
    if !upper.contains("#EXT-X-ENDLIST") {
      return .livePlaylist
    }
    return nil
  }
}

private extension String {
  var containsHLSMasterPlaylistTags: Bool {
    let upper = uppercased()
    return upper.contains("#EXT-X-STREAM-INF:") || upper.contains("#EXT-X-I-FRAME-STREAM-INF:")
  }
}
