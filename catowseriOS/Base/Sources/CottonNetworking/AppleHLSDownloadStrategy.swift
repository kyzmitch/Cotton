//
//  AppleHLSDownloadStrategy.swift
//  CottonNetworking
//

import Foundation
@preconcurrency import ReactiveSwift

/// AVFoundation HLS offline download (Decision 8). Only CottonNetworking code that imports AVFoundation download types.
@available(macOS 13, iOS 16, *)
public final class AppleHLSDownloadStrategy: VideoDownloadStrategy, @unchecked Sendable {
  /// Spike criterion 6: peak ≈ `.movpkg` size only (no export copy).
  public static let peakDiskUseFactor: Double = 1.0

  private let gating: any HLSInAppPlaybackGating
  private let downloadSession: any HLSAssetDownloadSessioning
  private let variantLister: any HLSVariantListing
  private let packagePersisting: any HLSDownloadPackagePersisting
  private let preflightChecker: HLSPlaylistPreflightChecker

  public init(
    gating: any HLSInAppPlaybackGating = AlwaysAllowHLSInAppPlayback(),
    downloadSession: any HLSAssetDownloadSessioning = AVFoundationHLSAssetDownloadSession.shared,
    variantLister: any HLSVariantListing = AVFoundationHLSVariantLister(),
    packagePersisting: any HLSDownloadPackagePersisting = PassThroughHLSDownloadPackagePersisting(),
    preflightChecker: HLSPlaylistPreflightChecker = HLSPlaylistPreflightChecker(
      drmReader: AVFoundationHLSAssetDRMReader()
    )
  ) {
    self.gating = gating
    self.downloadSession = downloadSession
    self.variantLister = variantLister
    self.packagePersisting = packagePersisting
    self.preflightChecker = preflightChecker
    self.downloadSession.prepareForDownloads()
  }

  public func qualityOptions(
    for file: Downloadable,
    context: VideoQualityListingContext
  ) async throws -> [VideoQualityOption] {
    guard gating.allowHLSInAppPlayback() else { return [] }
    try await throwIfPreflightRefuses(file: file, headers: context.requestHeaders)
    let duration = context.durationSeconds ?? file.qualityListingDurationSeconds
    let request = makeListingRequest(for: file, headers: context.requestHeaders)
    let variants = try await variantLister.listVariants(for: request)
    return variants.videoQualityOptions(durationSeconds: duration)
  }

  public func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer {
    _ = session
    guard gating.allowHLSInAppPlayback() else {
      return FileDownloadProducer { observer, _ in
        observer.send(error: .hlsInAppPlaybackDisabled)
      }
    }

    let qualityContext = file.asQualityChoosingDownloadable()
    let variantPreference = qualityContext?.hlsVariantPreference ?? .highest
    let chosenQuality = qualityContext?.chosenVideoQuality
    let duration = file.qualityListingDurationSeconds
    let request = HLSAssetDownloadRequest(
      playlistURL: file.url,
      requestHeaders: file.requestHeaders,
      assetTitle: file.fileName,
      variantPreference: variantPreference,
      preloadedVariants: []
    )

    return FileDownloadProducer { observer, lifetime in
      let pending = PendingHLSAssetDownloadCancellable()
      let events = HLSDownloadObserverBridge(observer)
      lifetime.observeEnded {
        pending.cancel()
      }

      let downloadSession = self.downloadSession
      let variantLister = self.variantLister
      let packagePersisting = self.packagePersisting
      let preflightChecker = self.preflightChecker
      let requestHeaders = file.requestHeaders
      let sourceMarkedProtected = self.sourceMarkedProtected(for: file)

      Task {
        do {
          if let refusal = try await preflightChecker.check(
            playlistURL: request.playlistURL,
            requestHeaders: requestHeaders,
            sourceMarkedProtected: sourceMarkedProtected
          ) {
            events.send(error: .hlsRefused(refusal))
            return
          }
          let variants = try await variantLister.listVariants(for: request)
          let chosenIndex = Self.chosenVariantIndex(
            variants: variants,
            chosenQuality: chosenQuality,
            preference: variantPreference,
            durationSeconds: duration
          )
          let enrichedRequest = HLSAssetDownloadRequest(
            playlistURL: request.playlistURL,
            requestHeaders: request.requestHeaders,
            assetTitle: request.assetTitle,
            variantPreference: variantPreference,
            preloadedVariants: variants
          )
          let handle = downloadSession.startDownload(
            enrichedRequest,
            chosenVariantIndex: chosenIndex,
            progress: { progress in
              events.send(value: .progress(progress))
            },
            completion: { result in
              switch result {
              case .success(let packageURL):
                do {
                  let finishedURL = try packagePersisting.finishSuccessfulDownload(
                    packageURL: packageURL,
                    assetTitle: request.assetTitle
                  )
                  events.send(value: .complete(finishedURL))
                  events.sendCompleted()
                } catch let error as DownloadError {
                  events.send(error: error)
                } catch {
                  events.send(error: DownloadError.mappingDownloadFailure(error))
                }
              case .failure(let error):
                events.send(error: DownloadError.mappingDownloadFailure(error))
              }
            }
          )
          pending.setInner(handle)
        } catch let error as DownloadError {
          events.send(error: error)
        } catch {
          events.send(error: DownloadError.mappingDownloadFailure(error))
        }
      }
    }
  }

  public func peakDiskUse(
    for file: Downloadable,
    probedSizeBytes: Int?,
    chosenQuality: VideoQualityOption?
  ) -> Int64? {
    _ = file
    _ = probedSizeBytes
    guard let chosenQuality, let estimatedBytes = chosenQuality.estimatedBytes else { return nil }
    return Int64((Double(estimatedBytes) * Self.peakDiskUseFactor).rounded())
  }

  private func throwIfPreflightRefuses(file: Downloadable, headers: [String: String]) async throws {
    if let refusal = try await preflightChecker.check(
      playlistURL: file.url,
      requestHeaders: headers.isEmpty ? file.requestHeaders : headers,
      sourceMarkedProtected: sourceMarkedProtected(for: file)
    ) {
      throw DownloadError.hlsRefused(refusal)
    }
  }

  private func sourceMarkedProtected(for file: Downloadable) -> Bool {
    (file as? HLSProtectionFlagProviding)?.sourceMarkedProtected ?? false
  }

  private func makeListingRequest(for file: Downloadable, headers: [String: String]) -> HLSAssetDownloadRequest {
    HLSAssetDownloadRequest(
      playlistURL: file.url,
      requestHeaders: headers.isEmpty ? file.requestHeaders : headers,
      assetTitle: file.fileName,
      variantPreference: .highest,
      preloadedVariants: []
    )
  }

  private static func chosenVariantIndex(
    variants: [HLSVariantDescriptor],
    chosenQuality: VideoQualityOption?,
    preference: HLSVariantPreference,
    durationSeconds: Double?
  ) -> Int? {
    if let chosenQuality {
      return chosenQuality.variantIndex
    }
    return variants.option(matching: preference, durationSeconds: durationSeconds)?.variantIndex
  }
}

private final class HLSDownloadObserverBridge: @unchecked Sendable {
  private let observer: Signal<ProgressResponse<URL>, DownloadError>.Observer

  init(_ observer: Signal<ProgressResponse<URL>, DownloadError>.Observer) {
    self.observer = observer
  }

  func send(value: ProgressResponse<URL>) {
    observer.send(value: value)
  }

  func send(error: DownloadError) {
    observer.send(error: error)
  }

  func sendCompleted() {
    observer.sendCompleted()
  }
}

/// Passes the user's explicit quality choice and default-preference fallback for HLS downloads.
public protocol VideoQualityChoosingDownloadable: Downloadable {
  var chosenVideoQuality: VideoQualityOption? { get }
  var hlsVariantPreference: HLSVariantPreference { get }
}

extension ConfiguredDownload: VideoQualityChoosingDownloadable {
  public var hlsVariantPreference: HLSVariantPreference {
    hlsVariantPreferenceValue
  }
}

private extension Downloadable {
  func asQualityChoosingDownloadable() -> VideoQualityChoosingDownloadable? {
    self as? VideoQualityChoosingDownloadable
  }

  var qualityListingDurationSeconds: Double? {
    (self as? VideoDurationProvidingDownloadable)?.qualityListingDurationSeconds
      ?? (self as? ConfiguredDownload)?.qualityListingDurationSeconds
  }
}
