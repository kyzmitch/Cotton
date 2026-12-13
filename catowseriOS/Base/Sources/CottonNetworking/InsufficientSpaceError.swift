//
//  InsufficientSpaceError.swift
//  CottonNetworking
//

import Foundation

public struct InsufficientSpaceError: Error, Equatable, Sendable {
  public let requiredBytes: Int64
  public let availableBytes: Int64
  public let bytesToFree: Int64

  public init(requiredBytes: Int64, availableBytes: Int64, reserveBytes: Int64) {
    self.requiredBytes = requiredBytes
    self.availableBytes = availableBytes
    self.bytesToFree = max(0, requiredBytes + reserveBytes - availableBytes)
  }
}