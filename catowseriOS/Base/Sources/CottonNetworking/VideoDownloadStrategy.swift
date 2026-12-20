//
//  VideoDownloadStrategy.swift
//  CottonNetworking
//

import Alamofire
import Foundation
@preconcurrency import ReactiveSwift

public protocol VideoDownloadStrategy: Sendable {
  func qualityOptions(for file: Downloadable, context: VideoQualityListingContext) async throws
    -> [VideoQualityOption]
  func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer
  func peakDiskUse(
    for file: Downloadable,
    probedSizeBytes: Int?,
    chosenQuality: VideoQualityOption?
  ) -> Int64?
}

public extension VideoDownloadStrategy {
  func qualityOptions(for file: Downloadable, context: VideoQualityListingContext) async throws -> [VideoQualityOption] {
    _ = file
    _ = context
    return []
  }

  func peakDiskUse(
    for file: Downloadable,
    probedSizeBytes: Int?,
    chosenQuality: VideoQualityOption? = nil
  ) -> Int64? {
    _ = file
    _ = chosenQuality
    guard let probedSizeBytes else { return nil }
    return Int64(probedSizeBytes)
  }
}

/// Abstraction over Alamofire sessions for tests.
public protocol DownloadSessioning: Sendable {
  func download(_ file: Downloadable) -> FileDownloadProducer
  func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer
}

public struct DefaultDownloadSession: DownloadSessioning {
  public init() {}

  public func download(_ file: Downloadable) -> FileDownloadProducer {
    CottonNetworking.download(file: file, session: DefaultDownloadSession.sharedStorage.session)
  }

  public func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer {
    fetchRemoteResourceInfo(url: url, headers: headers, session: DefaultDownloadSession.sharedStorage.session)
  }
}

extension DefaultDownloadSession {
  public static let sharedStorage = DownloadSessionProviderStorage()
}

public final class DownloadSessionProviderStorage: @unchecked Sendable {
  public let session: Session
  public init(session: Session = Session(redirectHandler: HTTPOnlyDownloadRedirectHandler())) {
    self.session = session
  }
}
