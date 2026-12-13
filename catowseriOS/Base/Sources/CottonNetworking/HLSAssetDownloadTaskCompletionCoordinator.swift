//
//  HLSAssetDownloadTaskCompletionCoordinator.swift
//  CottonNetworking
//

import Foundation

/// Applies HLSCatalog-style completion: store the package in `didFinishDownloadingTo`, finish in `didCompleteWithError`.
@available(macOS 13, iOS 16, *)
final class HLSAssetDownloadTaskCompletionCoordinator: @unchecked Sendable {
  struct Handlers: Sendable {
    let progress: (@Sendable (Progress) -> Void)?
    let completion: (@Sendable (Result<URL, Error>) -> Void)?
  }

  private let lock = NSLock()
  private var packageLocationsByTaskID: [Int: URL] = [:]
  private var handlersByTaskID: [Int: Handlers] = [:]
  private let deletePackage: @Sendable (URL) -> Void
  private var deletedLocationsStorage: [URL] = []

  var deletedLocations: [URL] {
    lock.lock()
    defer { lock.unlock() }
    return deletedLocationsStorage
  }

  init(deletePackage: (@Sendable (URL) -> Void)? = nil) {
    if let deletePackage {
      self.deletePackage = deletePackage
    } else {
      self.deletePackage = { url in
        try? FileManager.default.removeItem(at: url)
      }
    }
  }

  func setHandlers(_ handlers: Handlers, for taskID: Int) {
    lock.lock()
    handlersByTaskID[taskID] = handlers
    lock.unlock()
  }

  func reportProgress(_ progress: Progress, taskID: Int) {
    lock.lock()
    let handler = handlersByTaskID[taskID]?.progress
    lock.unlock()
    handler?(progress)
  }

  func recordDownloadFinished(at location: URL, taskID: Int) {
    lock.lock()
    packageLocationsByTaskID[taskID] = location
    lock.unlock()
  }

  func protectedRelativePaths(homeDirectory: String = NSHomeDirectory()) -> Set<String> {
    lock.lock()
    let locations = packageLocationsByTaskID.values
    lock.unlock()
    return Set(locations.compactMap { HLSOfflinePackagePathResolver.relativePath(from: $0, homeDirectory: homeDirectory) })
  }

  @discardableResult
  func complete(taskID: Int, error: Error?) -> Bool {
    lock.lock()
    let location = packageLocationsByTaskID.removeValue(forKey: taskID)
    let handlers = handlersByTaskID.removeValue(forKey: taskID)
    lock.unlock()

    guard let handlers else {
      if let location {
        deletePackageAndRemember(location)
      }
      return false
    }

    if let error {
      if let location {
        deletePackageAndRemember(location)
      }
      handlers.completion?(.failure(HLSAssetDownloadTaskCompletionCoordinator.mapError(error)))
      return true
    }

    guard let location else {
      handlers.completion?(.failure(DownloadError.noCorrectDownloadDestination))
      return true
    }
    handlers.completion?(.success(location))
    return true
  }

  private func deletePackageAndRemember(_ location: URL) {
    deletePackage(location)
    lock.lock()
    deletedLocationsStorage.append(location)
    lock.unlock()
  }

  static func mapError(_ error: Error) -> DownloadError {
    let nsError = error as NSError
    if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
      return .networkError(URLError(.cancelled).localizedDescription)
    }
    return DownloadError(networkError: error)
  }
}

@available(macOS 13, iOS 16, *)
final class HLSAssetDownloadCleanupGate: @unchecked Sendable {
  private let lock = NSLock()
  private var ready = false
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func markReady() {
    lock.lock()
    ready = true
    let pending = waiters
    waiters = []
    lock.unlock()
    pending.forEach { $0.resume() }
  }

  func waitUntilReady() async {
    await withCheckedContinuation { continuation in
      lock.lock()
      if ready {
        lock.unlock()
        continuation.resume()
      } else {
        waiters.append(continuation)
        lock.unlock()
      }
    }
  }
}