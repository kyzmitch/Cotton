//
//  HLSDownloadErrorMapper.swift
//  CottonNetworking
//

import Foundation

public enum HLSDiskUsePolicy {
  /// Spike criterion 6: peak ≈ `.movpkg` size only (no export copy).
  public static let peakFactor: Double = 1.0
}

public enum HLSBuiltInDiskUsePolicy {
  /// Measured on Apple bipbop streams (task 3.2): TS 1.87×, fMP4 1.80×, separate-audio mux 2.00×.
  public static let peakFactor: Double = 2.01
}

public enum HLSDownloadErrorMapper {
  public static func mapDownloadFailure(_ error: Error) -> DownloadError {
    if let downloadError = error as? DownloadError {
      return enrichIfNeeded(downloadError)
    }
    if OutOfSpaceErrorMapping.isOutOfSpace(error) {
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
      return mapHTTPStatus(httpStatus, message: nsError.localizedDescription)
    }
    return .networkError(error.localizedDescription)
  }

  public static func mapHTTPStatus(_ status: Int, message: String) -> DownloadError {
    switch status {
    case 403:
      return refererLikelyFailure(message: message)
    default:
      return .httpStatus(status)
    }
  }

  private static func enrichIfNeeded(_ error: DownloadError) -> DownloadError {
    switch error {
    case .httpStatus(403):
      return refererLikelyFailure(message: error.localizedDescription)
    default:
      return error
    }
  }

  private static func refererLikelyFailure(message: String) -> DownloadError {
    .networkError(message + HLSDownloadMessages.failureRefererHint)
  }
}
