//
//  OutOfSpaceErrorMapping.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

extension Error {
  public var isOutOfSpace: Bool {
    if let downloadError = self as? DownloadError,
      case .insufficientSpace = downloadError {
      return true
    }
    let nsError = self as NSError
    if nsError.isOutOfSpaceNSError {
      return true
    }
    if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
      return underlying.isOutOfSpaceNSError
    }
    return false
  }
}

private extension NSError {
  var isOutOfSpaceNSError: Bool {
    if domain == NSCocoaErrorDomain, code == NSFileWriteOutOfSpaceError {
      return true
    }
    if domain == NSPOSIXErrorDomain, code == ENOSPC {
      return true
    }
    if domain == AVFoundationErrorDomain, code == AVError.diskFull.rawValue {
      return true
    }
    return false
  }
}
