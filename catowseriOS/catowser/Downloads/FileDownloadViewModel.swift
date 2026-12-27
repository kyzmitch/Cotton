//
//  FileDownloadViewModel.swift
//  catowser
//
//  Created by Andrei Ermoshin on 23/04/2019.
//  Copyright © 2019 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import Foundation
@preconcurrency import ReactiveSwift
import CoreBrowser
import CottonNetworking
import CottonPlugins
import CottonUseCases
import CottonLogs
import FeatureFlags
import FeatureFlagsKit

@MainActor
protocol FileDownloadDelegate: AnyObject {
  func didPressOpenFile(withLocal url: URL)
  func didEncounterInsufficientSpace(_ error: InsufficientSpaceError, lowerQualityWouldFit: Bool)
}

@MainActor
final class FileDownloadViewModel {
  private let batch: Downloadable
  private let videoSource: DetectedVideoSource?
  private let contextProvider: DownloadContextProviding?
  private let downloadUseCase: DownloadVideoSourceUseCase?
  private let ensureFreeSpace: EnsureFreeSpaceUseCase
  private let downloadSession: DownloadSessioning
  private let settings: DownloadPresentationSettingsReading

  private let downloadOutput: MutableProperty<DownloadState>
  private let resourceSizeOutput: MutableProperty<Int?>
  private var resolvedFileExtension: String?
  private var pendingChosenQuality: VideoQualityOption?
  private var lastChosenQuality: VideoQualityOption?
  private var lastHLSEngine: HLSDownloadEngine?
  private var builtInRetryConsumed = false

  lazy var downloadStateSignal: Signal<DownloadState, Never> = downloadOutput.signal
  lazy var resourceSizeSignal: Signal<Int?, Never> = resourceSizeOutput.signal

  var downloadState: DownloadState { downloadOutput.value }
  let labelText: String
  weak var delegate: FileDownloadDelegate?
  /// Set by the row before download when a lower quality would pass the free-space check (task 10.5).
  var lowerQualityWouldFit = false

  init(
    with batch: Downloadable,
    name: String,
    videoSource: DetectedVideoSource? = nil,
    contextProvider: DownloadContextProviding? = nil,
    downloadUseCase: DownloadVideoSourceUseCase? = nil,
    ensureFreeSpace: EnsureFreeSpaceUseCase = VideoDownloadDependencies.ensureFreeSpace,
    downloadSession: DownloadSessioning = VideoDownloadDependencies.downloadSession,
    settings: DownloadPresentationSettingsReading = FeatureManagerDownloadSettings.shared
  ) {
    self.batch = batch
    self.videoSource = videoSource
    self.contextProvider = contextProvider
    self.downloadUseCase = downloadUseCase
    self.ensureFreeSpace = ensureFreeSpace
    self.downloadSession = downloadSession
    self.settings = settings

    if let existing = batch.fileAtDestination() {
      downloadOutput = .init(.finished(existing))
    } else {
      downloadOutput = .init(.initial)
    }
    resourceSizeOutput = .init(nil)
    labelText = name
    probeRemoteResource()
  }

  func download(chosenQuality: VideoQualityOption? = nil) {
    pendingChosenQuality = chosenQuality
    builtInRetryConsumed = false
    Task { await startDownload(engineOverride: nil) }
  }

  func retryWithBuiltInDownloader() {
    builtInRetryConsumed = true
    pendingChosenQuality = lastChosenQuality
    Task { await startDownload(engineOverride: .builtIn) }
  }

  func reportFailure(_ error: DownloadError) {
    downloadOutput.value = .error(error)
  }

  func resetToInitialState() {
    downloadOutput.value = .initial
  }

  func restoreFinishedState(_ url: URL) {
    downloadOutput.value = .finished(url)
  }

  private func probeRemoteResource() {
    Task {
      let headers: [String: String]
      if let contextProvider, let videoSource {
        headers = await contextProvider.requestHeaders(
          forMediaURL: batch.url,
          pageURL: videoSource.pageURL
        )
      } else {
        headers = batch.requestHeaders
      }
      fetchRemoteResourceInfo(url: batch.url, headers: headers, session: DefaultDownloadSession.sharedStorage.session)
        .observe(on: QueueScheduler.main)
        .startWithResult { [weak self] result in
          guard let self else { return }
          switch result {
          case .success(let info):
            self.resourceSizeOutput.value = info.contentLength
            self.resolvedFileExtension = info.fileExtension
          case .failure(let error):
            CottonLogger.downloads.error("Fail to fetch file size: \(error.localizedDescription)")
          }
        }
    }
  }

  private func startDownload(engineOverride: HLSDownloadEngine?) async {
    downloadOutput.value = .started
    do {
      let producer: FileDownloadProducer
      if let videoSource, let downloadUseCase, let contextProvider {
        let headers = await contextProvider.requestHeaders(
          forMediaURL: videoSource.url,
          pageURL: videoSource.pageURL
        )
        let preference = await settings.videoQualityPreference()
        let hlsPreference: HLSVariantPreference = preference == .highest ? .highest : .lowest
        let engine: HLSDownloadEngine
        if let engineOverride {
          engine = engineOverride
        } else {
          engine = await settings.hlsDownloadEngine()
        }
        lastHLSEngine = videoSource.kind == .hls ? engine : nil
        lastChosenQuality = pendingChosenQuality
        let fileExtension = videoSource.kind == .hls && engine == .builtIn ? "mp4" : resolvedFileExtension
        let configured = ConfiguredDownload(
          base: videoSource,
          requestHeaders: headers,
          fileExtension: fileExtension,
          hlsVariantPreference: hlsPreference,
          chosenVideoQuality: pendingChosenQuality
        )
        pendingChosenQuality = nil
        producer = try downloadUseCase.startDownload(
          source: videoSource,
          configured: configured,
          probedSizeBytes: resourceSizeOutput.value,
          session: downloadSession,
          hlsEngine: engine
        )
      } else {
        try ensureFreeSpace.execute(requiredBytes: resourceSizeOutput.value.map(Int64.init))
        producer = downloadSession.download(batch)
      }
      observe(producer)
    } catch let error as DownloadError {
      await handleDownloadError(error)
    } catch {
      downloadOutput.value = .error(DownloadError(networkError: error))
    }
  }

  private func observe(_ producer: FileDownloadProducer) {
    producer.observe(on: QueueScheduler.main).startWithResult { [weak self] result in
      guard let self else { return }
      switch result {
      case .success(let value):
        switch value {
        case .progress(let progress):
          downloadOutput.value = .`in`(progress: CGFloat(progress.fractionCompleted))
        case .complete(let localURL):
          downloadOutput.value = .finished(localURL)
        @unknown default:
          fatalError("Not handled progress case")
        }
      case .failure(let error):
        Task { await handleDownloadError(error) }
      }
    }
  }

  private func handleDownloadError(_ error: DownloadError) async {
    CottonLogger.downloads.error("download error: \(error)")
    if case .insufficientSpace(let info) = error {
      downloadOutput.value = .insufficientSpace(info)
      delegate?.didEncounterInsufficientSpace(info, lowerQualityWouldFit: lowerQualityWouldFit)
      return
    }
    if case .outOfDiskSpace = error {
      let placeholder = InsufficientSpaceError(
        requiredBytes: 0,
        availableBytes: 0,
        reserveBytes: InsufficientSpaceError.reserveBytes
      )
      downloadOutput.value = .insufficientSpace(placeholder)
      delegate?.didEncounterInsufficientSpace(placeholder, lowerQualityWouldFit: lowerQualityWouldFit)
      return
    }
    if await shouldOfferOrStartBuiltInRetry(after: error) {
      return
    }
    downloadOutput.value = .error(error)
  }

  private func shouldOfferOrStartBuiltInRetry(after error: DownloadError) async -> Bool {
    guard videoSource?.kind == .hls else { return false }
    guard lastHLSEngine == .apple else { return false }
    guard !builtInRetryConsumed else { return false }
    if case .hlsRefused = error { return false }
    if error.isCancellation { return false }
    let policy = await settings.hlsBuiltInRetryPolicy()
    switch policy {
    case .automatic:
      builtInRetryConsumed = true
      pendingChosenQuality = lastChosenQuality
      await startDownload(engineOverride: .builtIn)
      return true
    case .ask:
      downloadOutput.value = .errorOfferingBuiltInRetry(error)
      return true
    }
  }
}

enum DownloadState: Equatable {
  case initial
  case started
  case `in`(progress: CGFloat)
  case finished(URL)
  case insufficientSpace(InsufficientSpaceError)
  case error(DownloadError)
  case errorOfferingBuiltInRetry(DownloadError)

  static func == (lhs: DownloadState, rhs: DownloadState) -> Bool {
    switch (lhs, rhs) {
    case (.initial, .initial), (.started, .started):
      return true
    case (.`in`(let l), .`in`(let r)):
      return l == r
    case (.finished(let l), .finished(let r)):
      return l == r
    case (.insufficientSpace(let l), .insufficientSpace(let r)):
      return l == r
    case (.error(let l), .error(let r)):
      return l == r
    case (.errorOfferingBuiltInRetry(let l), .errorOfferingBuiltInRetry(let r)):
      return l == r
    default:
      return false
    }
  }
}

private extension DownloadError {
  var isCancellation: Bool {
    if case .networkError(let message) = self {
      return message == URLError(.cancelled).localizedDescription
        || message.localizedCaseInsensitiveContains("cancel")
    }
    return false
  }
}
