//
//  HLSPlaylistTextScanner.swift
//  CottonNetworking
//

import Foundation

extension String {
  public var hlsDownloadRefusal: HLSDownloadRefusal? {
    let upper = uppercased()
    if upper.contains("METHOD=SAMPLE-AES") {
      return .sampleAES
    }
    if lowercased().contains("skd://") {
      return .fairPlayKey
    }
    // `#EXT-X-ENDLIST` is a media-playlist tag. Master playlists never carry it.
    if containsHLSMasterPlaylistTags {
      return nil
    }
    if !upper.contains("#EXT-X-ENDLIST") {
      return .livePlaylist
    }
    return nil
  }

  fileprivate var containsHLSMasterPlaylistTags: Bool {
    let upper = uppercased()
    return upper.contains("#EXT-X-STREAM-INF:") || upper.contains("#EXT-X-I-FRAME-STREAM-INF:")
  }
}
