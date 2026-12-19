//
//  DownloadError.swift
//  CottonNetworking
//
//  Created by Andrey Ermoshin on 09.12.2024.
//  Copyright © 2024 Cotton (Catowser). All rights reserved.
//

import Foundation

/// Download error
public enum DownloadError: LocalizedError, Equatable {
  case zombyInstance
  case noDocumentsDirectory
  case noAppGroupDirectory
  case failedCreateFileProviderFolder
  case noCorrectDownloadDestination
  case failedExcludeFromBackup(String)
  case networkError(String)
  case noHttpHeadersInResponse
  case noContentLengthHeader
  case stringToIntFailed
  case urlRequestInit(String)
  case httpStatus(Int)
  case insufficientSpace(InsufficientSpaceError)
  case outOfDiskSpace
  case unsupportedVideoKind
  case hlsInAppPlaybackDisabled
  case hlsRefused(HLSDownloadRefusal)
  case hlsAssemblyUnsupported
  case redirectRefused

  public static func == (lhs: DownloadError, rhs: DownloadError) -> Bool {
    switch (lhs, rhs) {
    case (.httpStatus(let l), .httpStatus(let r)):
      return l == r
    case (.insufficientSpace(let l), .insufficientSpace(let r)):
      return l == r
    case (.hlsRefused(let l), .hlsRefused(let r)):
      return l == r
    case (.failedExcludeFromBackup(let l), .failedExcludeFromBackup(let r)):
      return l == r
    case (.networkError(let l), .networkError(let r)):
      return l == r
    case (.urlRequestInit(let l), .urlRequestInit(let r)):
      return l == r
    default:
      return String(describing: lhs) == String(describing: rhs)
    }
  }

  public var httpStatusCode: Int? {
    if case .httpStatus(let code) = self { return code }
    return nil
  }

  public var errorDescription: String? {
    switch self {
    case .failedExcludeFromBackup(let error):
      return "failed to exclude download url from backup: \(error)"
    case .networkError(let error):
      return "network error: \(error)"
    case .urlRequestInit(let error):
      return "failed to construct URLRequest: \(error)"
    case .httpStatus(let code):
      return "HTTP \(code)"
    case .insufficientSpace(let info):
      return "insufficient space: need \(info.requiredBytes), have \(info.availableBytes)"
    case .outOfDiskSpace:
      return "not enough storage"
    case .unsupportedVideoKind:
      return "video kind is not supported for download"
    case .hlsInAppPlaybackDisabled:
      return "HLS in-app downloads are disabled in settings"
    case .hlsRefused(let refusal):
      return HLSDownloadMessages.message(for: refusal)
    case .hlsAssemblyUnsupported:
      return HLSDownloadMessages.assemblyUnsupported
    case .redirectRefused:
      return "redirect to unsupported URL scheme refused"
    default:
      return "\(self)"
    }
  }
}

extension DownloadError {
  public init(failedExcludeFromBackup error: Error) {
    self = .failedExcludeFromBackup(error.localizedDescription)
  }

  public init(networkError error: Error) {
    self = .networkError(error.localizedDescription)
  }

  public init(urlRequestInit error: Error) {
    self = .urlRequestInit(error.localizedDescription)
  }
}
