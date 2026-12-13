import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct HLSAssetDownloadTaskCompletionCoordinatorTests {
  @Test func successReportsOnlyAfterCompletionWithNilError() async {
    let coordinator = HLSAssetDownloadTaskCompletionCoordinator(deletePackage: { _ in })
    let package = URL(fileURLWithPath: "/tmp/pkg.movpkg", isDirectory: true)
    let capture = CompletionCapture()
    coordinator.setHandlers(
      HLSAssetDownloadTaskCompletionCoordinator.Handlers(
        progress: nil,
        completion: { result in Task { await capture.store(result) } }
      ),
      for: 1
    )
    coordinator.recordDownloadFinished(at: package, taskID: 1)
    #expect(await capture.result == nil)
    _ = coordinator.complete(taskID: 1, error: nil)
    try? await Task.sleep(nanoseconds: 10_000_000)
    guard case .success(let url) = await capture.result else {
      Issue.record("expected success")
      return
    }
    #expect(url == package)
    #expect(coordinator.deletedLocations.isEmpty)
  }

  @Test func cancelledTaskDeletesPackageAndReportsFailure() async {
    let coordinator = HLSAssetDownloadTaskCompletionCoordinator()
    let package = URL(fileURLWithPath: "/tmp/leak.movpkg", isDirectory: true)
    let capture = CompletionCapture()
    coordinator.setHandlers(
      HLSAssetDownloadTaskCompletionCoordinator.Handlers(
        progress: nil,
        completion: { result in Task { await capture.store(result) } }
      ),
      for: 2
    )
    coordinator.recordDownloadFinished(at: package, taskID: 2)
    _ = coordinator.complete(taskID: 2, error: URLError(.cancelled))
    try? await Task.sleep(nanoseconds: 10_000_000)
    guard case .failure(let error) = await capture.result,
          let downloadError = error as? DownloadError,
          case .networkError(let message) = downloadError else {
      Issue.record("expected cancelled network error")
      return
    }
    #expect(message == URLError(.cancelled).localizedDescription)
    #expect(coordinator.deletedLocations == [package])
  }

  @Test func failedTaskDeletesPackageAndReportsFailure() async {
    let coordinator = HLSAssetDownloadTaskCompletionCoordinator()
    let package = URL(fileURLWithPath: "/tmp/fail.movpkg", isDirectory: true)
    let capture = CompletionCapture()
    coordinator.setHandlers(
      HLSAssetDownloadTaskCompletionCoordinator.Handlers(
        progress: nil,
        completion: { result in Task { await capture.store(result) } }
      ),
      for: 3
    )
    coordinator.recordDownloadFinished(at: package, taskID: 3)
    let failure = NSError(domain: "test", code: 403)
    _ = coordinator.complete(taskID: 3, error: failure)
    try? await Task.sleep(nanoseconds: 10_000_000)
    guard case .failure = await capture.result else {
      Issue.record("expected mapped network failure")
      return
    }
    #expect(coordinator.deletedLocations == [package])
  }

  @Test func orphanCancelledTaskDeletesPackageWithoutHandlers() {
    let coordinator = HLSAssetDownloadTaskCompletionCoordinator()
    let package = URL(fileURLWithPath: "/tmp/stale.movpkg", isDirectory: true)
    coordinator.recordDownloadFinished(at: package, taskID: 99)
    let handled = coordinator.complete(taskID: 99, error: URLError(.cancelled))
    #expect(handled == false)
    #expect(coordinator.deletedLocations == [package])
  }

  @Test func orphanSuccessfulTaskDeletesPackageWithoutHandlers() {
    let coordinator = HLSAssetDownloadTaskCompletionCoordinator()
    let package = URL(fileURLWithPath: "/tmp/stale-success.movpkg", isDirectory: true)
    coordinator.recordDownloadFinished(at: package, taskID: 100)
    let handled = coordinator.complete(taskID: 100, error: nil)
    #expect(handled == false)
    #expect(coordinator.deletedLocations == [package])
  }

  @Test func cleanupGateBlocksUntilMarkedReady() async {
    let gate = HLSAssetDownloadCleanupGate()
    let ready = ReadyFlag()
    Task {
      await gate.waitUntilReady()
      await ready.mark()
    }
    try? await Task.sleep(nanoseconds: 50_000_000)
    #expect(await ready.isReady() == false)
    gate.markReady()
    try? await Task.sleep(nanoseconds: 50_000_000)
    #expect(await ready.isReady() == true)
  }

  @Test func launchDownloadStartsOnlyAfterStaleCleanupFinishes() async {
    let gate = HLSAssetDownloadCleanupGate()
    let order = EventOrder()

    Task {
      await gate.waitUntilReady()
      await order.append("download-started")
    }

    await order.append("cleanup-running")
    try? await Task.sleep(nanoseconds: 50_000_000)
    #expect(await order.snapshot() == ["cleanup-running"])

    gate.markReady()
    try? await Task.sleep(nanoseconds: 50_000_000)
    #expect(await order.snapshot() == ["cleanup-running", "download-started"])
  }
}

private actor CompletionCapture {
  private(set) var result: Result<URL, Error>?

  func store(_ result: Result<URL, Error>) {
    self.result = result
  }
}

private actor EventOrder {
  private var events: [String] = []

  func append(_ event: String) {
    events.append(event)
  }

  func snapshot() -> [String] {
    events
  }
}

private actor ReadyFlag {
  private var ready = false

  func mark() {
    ready = true
  }

  func isReady() -> Bool {
    ready
  }
}