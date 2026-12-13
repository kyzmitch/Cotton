//
//  ConfiguredDownload.swift
//  CottonNetworking
//

import Foundation

/// Decorates a `Downloadable` with request context and an optional resolved extension.
public struct ConfiguredDownload: Downloadable, Sendable {
  public let base: AnyDownloadable
  public let requestHeaders: [String: String]
  public let fileExtension: String?
  public let hlsVariantPreferenceValue: HLSVariantPreference
  public let chosenVideoQuality: VideoQualityOption?

  public init(
    base: Downloadable,
    requestHeaders: [String: String] = [:],
    fileExtension: String? = nil,
    hlsVariantPreference: HLSVariantPreference = .highest,
    chosenVideoQuality: VideoQualityOption? = nil
  ) {
    self.base = AnyDownloadable(base)
    self.requestHeaders = requestHeaders
    self.fileExtension = fileExtension
    self.hlsVariantPreferenceValue = hlsVariantPreference
    self.chosenVideoQuality = chosenVideoQuality
  }

  public var url: URL { base.url }
  public var hostname: String { base.hostname }
  public var fileDescription: String { base.fileDescription }
  public var fileName: String { base.fileName }
  public var excludeFromBackup: Bool { base.excludeFromBackup }

  public var qualityListingDurationSeconds: Double? {
    (base as? VideoDurationProvidingDownloadable)?.qualityListingDurationSeconds
  }
}

/// Optional duration from the page/sniffer for HLS size estimates (task 10.5 supplies this).
public protocol VideoDurationProvidingDownloadable: Downloadable {
  var qualityListingDurationSeconds: Double? { get }
}

/// Type-erased `Downloadable` for composition.
public struct AnyDownloadable: Downloadable, Sendable {
  private let _url: URL
  private let _hostname: String
  private let _fileDescription: String
  private let _fileName: String
  private let _excludeFromBackup: Bool

  public init(_ base: Downloadable) {
    _url = base.url
    _hostname = base.hostname
    _fileDescription = base.fileDescription
    _fileName = base.fileName
    _excludeFromBackup = base.excludeFromBackup
  }

  public var url: URL { _url }
  public var hostname: String { _hostname }
  public var fileDescription: String { _fileDescription }
  public var fileName: String { _fileName }
  public var excludeFromBackup: Bool { _excludeFromBackup }
}