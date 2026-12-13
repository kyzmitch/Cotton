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

  private let downloadOutput: MutableProperty<DownloadState>
  private let resourceSizeOutput: MutableProperty<Int?>
  private var resolvedFileExtension: String?
  private var pendingChosenQuality: VideoQualityOption?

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
    downloadSession: DownloadSessioning = VideoDownloadDependencies.downloadSession
  ) {
    self.batch = batch
    self.videoSource = videoSource
    self.contextProvider = contextProvider
    self.downloadUseCase = downloadUseCase
    self.ensureFreeSpace = ensureFreeSpace
    self.downloadSession = downloadSession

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
    Task { await startDownload() }
  }

  func reportFailure(_ error: DownloadError) {
    downloadOutput.value = .error(error)
  }

  func resetToInitialState() {
    downloadOutput.value = .initial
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
      fetchRemoteResourceInfo(url: batch.url, headers: headers, session: DownloadSessionProvider.shared.session)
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

  private func startDownload() async {
    downloadOutput.value = .started
    do {
      let producer: FileDownloadProducer
      if let videoSource, let downloadUseCase, let contextProvider {
        let headers = await contextProvider.requestHeaders(
          forMediaURL: videoSource.url,
          pageURL: videoSource.pageURL
        )
        let preference = await FeatureManager.shared.videoQualityPreferenceValue()
        let hlsPreference: HLSVariantPreference = preference == .highest ? .highest : .lowest
        let configured = ConfiguredDownload(
          base: videoSource,
          requestHeaders: headers,
          fileExtension: resolvedFileExtension,
          hlsVariantPreference: hlsPreference,
          chosenVideoQuality: pendingChosenQuality
        )
        pendingChosenQuality = nil
        producer = try downloadUseCase.startDownload(
          source: videoSource,
          configured: configured,
          probedSizeBytes: resourceSizeOutput.value,
          session: downloadSession
        )
      } else {
        try ensureFreeSpace.execute(requiredBytes: resourceSizeOutput.value.map(Int64.init))
        producer = downloadSession.download(batch)
      }
      observe(producer)
    } catch let error as DownloadError {
      handleDownloadError(error)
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
        handleDownloadError(error)
      }
    }
  }

  private func handleDownloadError(_ error: DownloadError) {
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
        reserveBytes: DiskSpacePolicy.reserveBytes
      )
      downloadOutput.value = .insufficientSpace(placeholder)
      delegate?.didEncounterInsufficientSpace(placeholder, lowerQualityWouldFit: lowerQualityWouldFit)
      return
    }
    downloadOutput.value = .error(error)
  }
}

enum DownloadState: Equatable {
  case initial
  case started
  case `in`(progress: CGFloat)
  case finished(URL)
  case insufficientSpace(InsufficientSpaceError)
  case error(DownloadError)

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
    default:
      return false
    }
  }
}