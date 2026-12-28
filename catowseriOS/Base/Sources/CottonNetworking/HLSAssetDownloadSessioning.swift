//
//  HLSAssetDownloadSessioning.swift
//  CottonNetworking
//

import Foundation

public struct HLSAssetDownloadRequest: Sendable, Equatable {
  public let playlistURL: URL
  public let requestHeaders: [String: String]
  public let assetTitle: String
  public let variantPreference: HLSVariantPreference
  public let preloadedVariants: [HLSVariantDescriptor]

  public init(
    playlistURL: URL,
    requestHeaders: [String: String],
    assetTitle: String,
    variantPreference: HLSVariantPreference,
    preloadedVariants: [HLSVariantDescriptor] = []
  ) {
    self.playlistURL = playlistURL
    self.requestHeaders = requestHeaders
    self.assetTitle = assetTitle
    self.variantPreference = variantPreference
    self.preloadedVariants = preloadedVariants
  }
}

/// Abstraction over `AVAssetDownloadURLSession` for unit tests.
public protocol HLSAssetDownloadCancellable: Sendable {
  func cancel()
}

public protocol HLSAssetDownloadSessioning: AnyObject, Sendable {
  /// Cancel stale background tasks and delete partial packages (no resume across relaunch).
  func prepareForDownloads()
  func waitUntilCleanupIsReady() async
  func protectedOfflinePackageRelativePaths() -> Set<String>
  func startDownload(
    _ request: HLSAssetDownloadRequest,
    chosenVariantIndex: Int?,
    progress: @escaping @Sendable (Progress) -> Void,
    completion: @escaping @Sendable (Result<URL, Error>) -> Void
  ) -> any HLSAssetDownloadCancellable
}

/// Loads variant descriptors from a remote master playlist (production uses `AVURLAsset`).
public protocol HLSVariantListing: Sendable {
  func listVariants(for request: HLSAssetDownloadRequest) async throws -> [HLSVariantDescriptor]
}

final class PendingHLSAssetDownloadCancellable: HLSAssetDownloadCancellable, @unchecked Sendable {
  private let lock = NSLock()
  private var inner: HLSAssetDownloadCancellable?
  private var cancelled = false

  func setInner(_ inner: HLSAssetDownloadCancellable) {
    lock.lock()
    if cancelled {
      lock.unlock()
      inner.cancel()
      return
    }
    self.inner = inner
    lock.unlock()
  }

  func cancel() {
    lock.lock()
    cancelled = true
    let active = inner
    lock.unlock()
    active?.cancel()
  }
}