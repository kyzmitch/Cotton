//
//  AppleHLSDownloadStrategy.swift
//  CottonNetworking
//

import Foundation
@preconcurrency import ReactiveSwift

/// AVFoundation HLS offline download (Decision 8). Only CottonNetworking code that imports AVFoundation download types.
@available(macOS 13, iOS 16, *)
public final class AppleHLSDownloadStrategy: VideoDownloadStrategy, @unchecked Sendable {
  private let gating: any HLSInAppPlaybackGating
  private let downloadSession: any HLSAssetDownloadSessioning
  private let variantLister: any HLSVariantListing
  private let packagePersisting: any HLSDownloadPackagePersisting

  public init(
    gating: any HLSInAppPlaybackGating = AlwaysAllowHLSInAppPlayback(),
    downloadSession: any HLSAssetDownloadSessioning = AVFoundationHLSAssetDownloadSession.shared,
    variantLister: any HLSVariantListing = AVFoundationHLSVariantLister(),
    packagePersisting: any HLSDownloadPackagePersisting = PassThroughHLSDownloadPackagePersisting()
  ) {
    self.gating = gating
    self.downloadSession = downloadSession
    self.variantLister = variantLister
    self.packagePersisting = packagePersisting
    self.downloadSession.prepareForDownloads()
  }

  public func qualityOptions(
    for file: Downloadable,
    context: VideoQualityListingContext
  ) async throws -> [VideoQualityOption] {
    guard gating.allowHLSInAppPlayback() else { return [] }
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
      lifetime.observeEnded {
        pending.cancel()
      }

      Task {
        do {
          let variants = try await self.variantLister.listVariants(for: request)
          let chosenIndex = self.chosenVariantIndex(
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
          let handle = self.downloadSession.startDownload(
            enrichedRequest,
            chosenVariantIndex: chosenIndex,
            progress: { progress in
              observer.send(value: .progress(progress))
            },
            completion: { result in
              switch result {
              case .success(let packageURL):
                do {
                  let finishedURL = try self.packagePersisting.finishSuccessfulDownload(
                    packageURL: packageURL,
                    assetTitle: request.assetTitle
                  )
                  observer.send(value: .complete(finishedURL))
                  observer.sendCompleted()
                } catch let error as DownloadError {
                  observer.send(error: error)
                } catch {
                  observer.send(error: DownloadError(networkError: error))
                }
              case .failure(let error):
                observer.send(error: DownloadError(networkError: error))
              }
            }
          )
          pending.setInner(handle)
        } catch {
          observer.send(error: DownloadError(networkError: error))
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
    if let chosenQuality, let estimatedBytes = chosenQuality.estimatedBytes {
      return estimatedBytes
    }
    guard let probedSizeBytes else { return nil }
    return Int64(probedSizeBytes)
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

  private func chosenVariantIndex(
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