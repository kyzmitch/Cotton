//
//  ProgressiveDownloadStrategy.swift
//  CottonNetworking
//

import Foundation

public struct ProgressiveDownloadStrategy: VideoDownloadStrategy {
  private let session: any DownloadSessioning

  public init(session: any DownloadSessioning = DefaultDownloadSession()) {
    self.session = session
  }

  public func download(file: Downloadable, session downloadSession: DownloadSessioning) -> FileDownloadProducer {
    return downloadSession.download(file)
  }

  public func peakDiskUse(
    for file: Downloadable,
    probedSizeBytes: Int?,
    chosenQuality: VideoQualityOption?
  ) -> Int64? {
    _ = file
    _ = chosenQuality
    guard let probedSizeBytes else { return nil }
    return Int64(probedSizeBytes)
  }
}
