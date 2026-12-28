//
//  DownloadContextProviding.swift
//  CottonNetworking
//

import Foundation

/// Supplies page-scoped HTTP context for media requests without importing WebKit.
@MainActor
public protocol DownloadContextProviding: AnyObject, Sendable {
  /// Headers to attach when requesting `mediaURL`, including `Cookie`, `Referer`, and `User-Agent` when known.
  func requestHeaders(forMediaURL mediaURL: URL, pageURL: URL?) async -> [String: String]
}