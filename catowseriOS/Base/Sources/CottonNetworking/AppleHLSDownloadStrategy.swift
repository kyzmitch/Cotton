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

  public init(
    gating: any HLSInAppPlaybackGating = AlwaysAllowHLSInAppPlayback(),
    downloadSession: any HLSAssetDownloadSessioning = AVFoundationHLSAssetDownloadSession.shared,
    variantLister: any HLSVariantListing = AVFoundationHLSVariantLister()
  ) {
    self.gating = gating
    self.downloadSession = downloadSession
    self.variantLister = variantLister
    self.downloadSession.prepareForDownloads()
  }

  public func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer {
    _ = session
    guard gating.allowHLSInAppPlayback() else {
      return FileDownloadProducer { observer, _ in
        observer.send(error: .hlsInAppPlaybackDisabled)
      }
    }

    let variantPreference = (file as? HLSVariantPreferringDownloadable)?.hlsVariantPreference ?? .highest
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
          let chosenIndex = HLSVariantPicker.chosenIndex(in: variants, preference: variantPreference)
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
                observer.send(value: .complete(packageURL))
                observer.sendCompleted()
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

  public func peakDiskUse(for file: Downloadable, probedSizeBytes: Int?) -> Int64? {
    _ = file
    guard let probedSizeBytes else { return nil }
    return Int64(probedSizeBytes)
  }
}

/// Optional variant preference on a download context (task 10 will supply explicit quality options).
public protocol HLSVariantPreferringDownloadable: Downloadable {
  var hlsVariantPreference: HLSVariantPreference { get }
}

extension ConfiguredDownload: HLSVariantPreferringDownloadable {
  public var hlsVariantPreference: HLSVariantPreference {
    hlsVariantPreferenceValue
  }
}