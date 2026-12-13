//
//  AVFoundationHLSAssetDownloadSession.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

@available(macOS 13, iOS 16, *)
final class HLSAssetDownloadCancellableHandle: HLSAssetDownloadCancellable, @unchecked Sendable {
  private let lock = NSLock()
  private var task: AVAssetDownloadTask?

  init(task: AVAssetDownloadTask? = nil) {
    self.task = task
  }

  func cancel() {
    lock.lock()
    let activeTask = task
    task = nil
    lock.unlock()
    activeTask?.cancel()
  }
}

@available(macOS 13, iOS 16, *)
private final class HLSAssetDownloadSessionDelegate: NSObject, AVAssetDownloadDelegate {
  let coordinator: HLSAssetDownloadTaskCompletionCoordinator

  init(coordinator: HLSAssetDownloadTaskCompletionCoordinator) {
    self.coordinator = coordinator
  }

  func urlSession(
    _ session: URLSession,
    assetDownloadTask: AVAssetDownloadTask,
    didLoad timeRange: CMTimeRange,
    totalTimeRangesLoaded loadedTimeRanges: [NSValue],
    timeRangeExpectedToLoad: CMTimeRange
  ) {
    let loaded = loadedTimeRanges
      .map { $0.timeRangeValue.duration.seconds }
      .reduce(0, +)
    let expected = timeRangeExpectedToLoad.duration.seconds
    let fraction = expected > 0 ? loaded / expected : 0
    let progress = Progress(totalUnitCount: 10_000)
    progress.completedUnitCount = Int64(fraction * 10_000)
    coordinator.reportProgress(progress, taskID: assetDownloadTask.taskIdentifier)
  }

  func urlSession(
    _ session: URLSession,
    assetDownloadTask: AVAssetDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    coordinator.recordDownloadFinished(at: location, taskID: assetDownloadTask.taskIdentifier)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard task is AVAssetDownloadTask else { return }
    coordinator.complete(taskID: task.taskIdentifier, error: error)
  }
}

@available(macOS 13, iOS 16, *)
public final class AVFoundationHLSAssetDownloadSession: HLSAssetDownloadSessioning, @unchecked Sendable {
  public static let shared = AVFoundationHLSAssetDownloadSession()

  private static let backgroundIdentifier = "com.ae.cotton-browser.hls-offline"

  private let lock = NSLock()
  private let coordinator: HLSAssetDownloadTaskCompletionCoordinator
  private let cleanupGate = HLSAssetDownloadCleanupGate()
  private let delegate: HLSAssetDownloadSessionDelegate
  private var session: AVAssetDownloadURLSession?
  private var prepared = false

  init(coordinator: HLSAssetDownloadTaskCompletionCoordinator? = nil) {
    let coordinator = coordinator ?? HLSAssetDownloadTaskCompletionCoordinator()
    self.coordinator = coordinator
    self.delegate = HLSAssetDownloadSessionDelegate(coordinator: coordinator)
  }

  public func waitUntilCleanupIsReady() async {
    prepareForDownloads()
    await cleanupGate.waitUntilReady()
  }

  public func protectedOfflinePackageRelativePaths() -> Set<String> {
    coordinator.protectedRelativePaths()
  }

  public func prepareForDownloads() {
    lock.lock()
    if prepared {
      lock.unlock()
      return
    }
    prepared = true
    let configuration = URLSessionConfiguration.background(
      withIdentifier: Self.backgroundIdentifier
    )
    configuration.isDiscretionary = false
    configuration.sessionSendsLaunchEvents = true
    let createdSession = AVAssetDownloadURLSession(
      configuration: configuration,
      assetDownloadDelegate: delegate,
      delegateQueue: OperationQueue()
    )
    session = createdSession
    lock.unlock()

    createdSession.getAllTasks { tasks in
      for task in tasks {
        task.cancel()
      }
      self.cleanupGate.markReady()
    }
  }

  public func startDownload(
    _ request: HLSAssetDownloadRequest,
    chosenVariantIndex: Int?,
    progress: @escaping @Sendable (Progress) -> Void,
    completion: @escaping @Sendable (Result<URL, Error>) -> Void
  ) -> any HLSAssetDownloadCancellable {
    prepareForDownloads()
    guard session != nil else {
      completion(.failure(DownloadError.zombyInstance))
      return HLSAssetDownloadCancellableHandle()
    }

    let pending = PendingHLSAssetDownloadCancellable()
    let options = HLSAssetURLRequestContext.avURLAssetOptions(
      url: request.playlistURL,
      requestHeaders: request.requestHeaders
    )

    Task {
      await self.cleanupGate.waitUntilReady()
      guard let session = self.session else {
        completion(.failure(DownloadError.zombyInstance))
        return
      }
      let asset = AVURLAsset(url: request.playlistURL, options: options)
      do {
        let task: AVAssetDownloadTask
        if let chosenVariantIndex {
          let variants = try await asset.load(.variants)
          guard chosenVariantIndex < variants.count else {
            completion(.failure(DownloadError.networkError("HLS variant index out of range")))
            return
          }
          let mediaSelection = try await asset.load(.preferredMediaSelection)
          let configuration = AVAssetDownloadConfiguration(asset: asset, title: request.assetTitle)
          configuration.primaryContentConfiguration.variantQualifiers = [
            AVAssetVariantQualifier(variant: variants[chosenVariantIndex]),
          ]
          configuration.primaryContentConfiguration.mediaSelections = [mediaSelection]
          task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
        } else {
          guard let legacyTask = session.makeAssetDownloadTask(
            asset: asset,
            assetTitle: request.assetTitle,
            assetArtworkData: nil,
            options: nil
          ) else {
            completion(.failure(DownloadError.networkError("could not create HLS download task")))
            return
          }
          task = legacyTask
        }
        self.begin(task: task, progress: progress, completion: completion)
        pending.setInner(HLSAssetDownloadCancellableHandle(task: task))
      } catch {
        completion(.failure(error))
      }
    }
    return pending
  }

  private func begin(
    task: AVAssetDownloadTask,
    progress: @escaping @Sendable (Progress) -> Void,
    completion: @escaping @Sendable (Result<URL, Error>) -> Void
  ) {
    coordinator.setHandlers(
      HLSAssetDownloadTaskCompletionCoordinator.Handlers(progress: progress, completion: completion),
      for: task.taskIdentifier
    )
    task.resume()
  }
}