//
//  HLSInAppPlaybackGating.swift
//  CottonNetworking
//

import Foundation

/// Gates HLS offline downloads until task 10.3 wires `AllowHLSInAppPlayback` in FeatureManager.
public protocol HLSInAppPlaybackGating: Sendable {
  func allowHLSInAppPlayback() -> Bool
}

public struct AlwaysAllowHLSInAppPlayback: HLSInAppPlaybackGating {
  public init() {}
  public func allowHLSInAppPlayback() -> Bool { true }
}

public struct ClosureHLSInAppPlaybackGating: HLSInAppPlaybackGating {
  private let closure: @Sendable () -> Bool

  public init(_ closure: @escaping @Sendable () -> Bool) {
    self.closure = closure
  }

  public func allowHLSInAppPlayback() -> Bool {
    closure()
  }
}