//
//  HLSDownloadErrorMapper.swift
//  CottonNetworking
//

import Foundation

extension DownloadError {
  public static func mappingDownloadFailure(_ error: Error) -> DownloadError {
    if let downloadError = error as? DownloadError {
      return downloadError.enrichedIfNeeded()
    }
    if error.isOutOfSpace {
      return .outOfDiskSpace
    }
    let nsError = error as NSError
    if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
      return .networkError(URLError(.cancelled).localizedDescription)
    }
    if nsError.domain == "NSURLErrorDomain", nsError.code == 403 {
      return refererLikelyFailure(message: nsError.localizedDescription)
    }
    if let httpStatus = nsError.userInfo["HTTPStatusCode"] as? Int {
      return mappingHTTPStatus(httpStatus, message: nsError.localizedDescription)
    }
    return .networkError(error.localizedDescription)
  }

  public static func mappingHTTPStatus(_ status: Int, message: String) -> DownloadError {
    switch status {
    case 403:
      return refererLikelyFailure(message: message)
    default:
      return .httpStatus(status)
    }
  }

  private func enrichedIfNeeded() -> DownloadError {
    switch self {
    case .httpStatus(403):
      return Self.refererLikelyFailure(message: localizedDescription)
    default:
      return self
    }
  }

  private static func refererLikelyFailure(message: String) -> DownloadError {
    .networkError(message + HLSDownloadRefusal.failureRefererHint)
  }
}
