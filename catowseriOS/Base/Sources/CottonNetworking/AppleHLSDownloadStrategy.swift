//
//  AppleHLSDownloadStrategy.swift
//  CottonNetworking
//

import AVFoundation
import Foundation
@preconcurrency import ReactiveSwift

/// AVFoundation HLS offline download (task 9.3+). Only CottonNetworking code that imports AVFoundation download types (Decision 8).
public struct AppleHLSDownloadStrategy: VideoDownloadStrategy {
  public init() {}

  public func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer {
    _ = file
    _ = session
    return FileDownloadProducer { observer, _ in
      observer.send(error: .unsupportedVideoKind)
    }
  }

  public func peakDiskUse(for file: Downloadable, probedSizeBytes: Int?) -> Int64? {
    _ = file
    guard let probedSizeBytes else { return nil }
    return Int64(probedSizeBytes)
  }
}