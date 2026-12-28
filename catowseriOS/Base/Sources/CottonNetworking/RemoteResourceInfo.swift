//
//  RemoteResourceInfo.swift
//  CottonNetworking
//

import Foundation
@preconcurrency import ReactiveSwift

public struct RemoteResourceInfo: Equatable, Sendable {
  public let contentLength: Int?
  public let fileExtension: String?
  public let httpStatus: Int?

  public init(contentLength: Int?, fileExtension: String?, httpStatus: Int?) {
    self.contentLength = contentLength
    self.fileExtension = fileExtension
    self.httpStatus = httpStatus
  }
}

/// Reactive producer for a remote resource probe.
public typealias RemoteFileInfoProducer = SignalProducer<RemoteResourceInfo, DownloadError>