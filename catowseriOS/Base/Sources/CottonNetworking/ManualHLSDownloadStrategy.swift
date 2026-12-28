//
//  ManualHLSDownloadStrategy.swift
//  CottonNetworking
//

import Foundation
@preconcurrency import ReactiveSwift

/// Built-in HLS engine: playlist parse, segment download, AES-128, assembly to a Documents MP4.
public final class ManualHLSDownloadStrategy: VideoDownloadStrategy, @unchecked Sendable {
  /// Measured on Apple bipbop streams (task 3.2): TS 1.87×, fMP4 1.80×, separate-audio mux 2.00×.
  public static let peakDiskUseFactor: Double = 2.01

  private let engine: HLSManualDownloadEngine

  public init(engine: HLSManualDownloadEngine = HLSManualDownloadEngine()) {
    self.engine = engine
  }

  public func qualityOptions(
    for file: Downloadable,
    context: VideoQualityListingContext
  ) async throws -> [VideoQualityOption] {
    let headers = context.requestHeaders.isEmpty ? file.requestHeaders : context.requestHeaders
    let duration = context.durationSeconds
      ?? (file as? VideoDurationProvidingDownloadable)?.qualityListingDurationSeconds
      ?? (file as? ConfiguredDownload)?.qualityListingDurationSeconds
    let protected = (file as? HLSProtectionFlagProviding)?.sourceMarkedProtected ?? false
    return try await engine.qualityOptions(
      playlistURL: file.url,
      requestHeaders: headers,
      durationSeconds: duration,
      sourceMarkedProtected: protected
    )
  }

  public func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer {
    _ = session
    let qualityContext = file as? VideoQualityChoosingDownloadable
    let preference = qualityContext?.hlsVariantPreference ?? .highest
    let chosen = qualityContext?.chosenVideoQuality
    let duration = (file as? VideoDurationProvidingDownloadable)?.qualityListingDurationSeconds
      ?? (file as? ConfiguredDownload)?.qualityListingDurationSeconds

    return FileDownloadProducer { observer, lifetime in
      let engine = self.engine
      let downloadFile = HLSManualDownloadFile(file: file)
      let work = Task {
        do {
          let url = try await engine.download(
            file: downloadFile,
            chosenQuality: chosen,
            preference: preference,
            durationSeconds: duration,
            progress: { progress in
              observer.send(value: .progress(progress))
            }
          )
          observer.send(value: .complete(url))
          observer.sendCompleted()
        } catch let error as DownloadError {
          observer.send(error: error)
        } catch is CancellationError {
          observer.send(error: .networkError(URLError(.cancelled).localizedDescription))
        } catch {
          observer.send(error: DownloadError.mappingDownloadFailure(error))
        }
      }
      lifetime.observeEnded {
        work.cancel()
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
}
