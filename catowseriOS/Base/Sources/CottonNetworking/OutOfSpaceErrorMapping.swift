//
//  OutOfSpaceErrorMapping.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

public enum OutOfSpaceErrorMapping {
  public static func isOutOfSpace(_ error: Error) -> Bool {
    if let downloadError = error as? DownloadError,
      case .insufficientSpace = downloadError {
      return true
    }
    let nsError = error as NSError
    if isOutOfSpaceNSError(nsError) {
      return true
    }
    if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
      return isOutOfSpaceNSError(underlying)
    }
    return false
  }

  private static func isOutOfSpaceNSError(_ error: NSError) -> Bool {
    if error.domain == NSCocoaErrorDomain, error.code == NSFileWriteOutOfSpaceError {
      return true
    }
    if error.domain == NSPOSIXErrorDomain, error.code == ENOSPC {
      return true
    }
    if error.domain == AVFoundationErrorDomain, error.code == AVError.diskFull.rawValue {
      return true
    }
    return false
  }
}