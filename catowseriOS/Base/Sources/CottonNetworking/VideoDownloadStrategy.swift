//
//  VideoDownloadStrategy.swift
//  CottonNetworking
//

import Alamofire
import Foundation
@preconcurrency import ReactiveSwift

public protocol VideoDownloadStrategy: Sendable {
  func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer
  func peakDiskUse(for file: Downloadable, probedSizeBytes: Int?) -> Int64?
}

public extension VideoDownloadStrategy {
  func peakDiskUse(for file: Downloadable, probedSizeBytes: Int?) -> Int64? {
    _ = file
    return nil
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
    CottonNetworking.download(file: file, session: DownloadSessionProvider.shared.session)
  }

  public func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer {
    fetchRemoteResourceInfo(url: url, headers: headers, session: DownloadSessionProvider.shared.session)
  }
}

public enum DownloadSessionProvider {
  public static let shared = DownloadSessionProviderStorage()
}

public final class DownloadSessionProviderStorage: @unchecked Sendable {
  public let session: Session
  public init(session: Session = Session(redirectHandler: HTTPOnlyDownloadRedirectHandler())) {
    self.session = session
  }
}