//
//  FileDownloadViewModelTests.swift
//  CottonAppTests
//

import CottonNetworking
import CottonPlugins
import CottonUseCases
import Foundation
import ReactiveSwift
import Testing
@testable import Cotton

@MainActor
@Suite
struct FileDownloadViewModelTests {
    private final class DelegateSpy: FileDownloadDelegate {
        var insufficientSpaceCalls = 0
        var lastLowerQualityWouldFit: Bool?

        func didPressOpenFile(withLocal url: URL) {
            _ = url
        }

        func didEncounterInsufficientSpace(_ error: InsufficientSpaceError, lowerQualityWouldFit: Bool) {
            _ = error
            insufficientSpaceCalls += 1
            lastLowerQualityWouldFit = lowerQualityWouldFit
        }
    }

    private struct SimpleDownloadable: Downloadable {
        let url: URL
        let hostname: String
        let fileDescription: String
        let requestHeaders: [String: String]
        private let existingFile: URL?

        init(
            url: URL,
            name: String = "clip",
            existingFile: URL? = nil,
            requestHeaders: [String: String] = [:]
        ) {
            self.url = url
            self.hostname = url.host ?? "example.com"
            self.fileDescription = name
            self.requestHeaders = requestHeaders
            self.existingFile = existingFile
        }

        func fileAtDestination() -> URL? {
            existingFile
        }
    }

    private struct ThrowingEnsureFreeSpace: EnsureFreeSpaceUseCase {
        let error: DownloadError

        func execute(requiredBytes: Int64?) throws {
            _ = requiredBytes
            throw error
        }
    }

    private struct PlentyOfDiskSpace: DiskSpaceProviding {
        func availableCapacityBytes() -> AvailableDiskSpace { .known(10_000_000_000) }
    }

    private struct ScriptedSession: DownloadSessioning, @unchecked Sendable {
        let results: [Result<ProgressResponse<URL>, DownloadError>]

        func download(_ file: Downloadable) -> FileDownloadProducer {
            _ = file
            return FileDownloadProducer { observer, _ in
                for result in results {
                    switch result {
                    case .success(let event):
                        observer.send(value: event)
                        if case .complete = event {
                            observer.sendCompleted()
                        }
                    case .failure(let error):
                        observer.send(error: error)
                        return
                    }
                }
                observer.sendCompleted()
            }
        }

        func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer {
            _ = url
            _ = headers
            return RemoteFileInfoProducer { observer, _ in
                observer.sendCompleted()
            }
        }
    }

  private func requiredURL(_ string: String) -> URL {
    guard let url = URL(string: string) else {
      Issue.record("invalid URL: \(string)")
      return URL(fileURLWithPath: "/invalid")
    }
    return url
  }

  private func waitUntil(
    _ condition: @escaping @MainActor () -> Bool,
    timeout: Duration = .seconds(2)
  ) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
      if condition() {
        return
      }
      try await Task.sleep(for: .milliseconds(20))
    }
    Issue.record("Timed out waiting for view-model state")
  }

    @Test func downloadedDetectedSourceIsRediscoveredOnRowInit() throws {
        let source = DetectedVideoSource(
            url: requiredURL("https://cdn.example/video"),
            kind: .progressive,
            title: "Clip",
            pageURL: requiredURL("https://example.com/watch"),
            via: ["dom"]
        )
        let documents = try #require(
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        )
        let safeName = source.fileName.replacingOccurrences(of: " ", with: "_")
        let mp4 = documents.appendingPathComponent("\(safeName).mp4")
        try? FileManager.default.removeItem(at: mp4)
        try Data("fake-mp4".utf8).write(to: mp4)
        defer { try? FileManager.default.removeItem(at: mp4) }

        #expect(source.fileAtDestination()?.lastPathComponent == mp4.lastPathComponent)
        let batch: Downloadable = source
        #expect(batch.fileAtDestination()?.lastPathComponent == mp4.lastPathComponent)

        let vm = FileDownloadViewModel(
            with: source,
            name: "Clip-1",
            videoSource: source,
            ensureFreeSpace: ThrowingEnsureFreeSpace(error: .unsupportedVideoKind),
            downloadSession: ScriptedSession(results: [])
        )
        #expect(vm.downloadState == .finished(mp4))
    }

    @Test func beginsInInitialStateWhenNoLocalFile() {
        let vm = FileDownloadViewModel(
            with: SimpleDownloadable(url: requiredURL("https://cdn.example/a.mp4")),
            name: "Clip",
            ensureFreeSpace: ThrowingEnsureFreeSpace(error: .unsupportedVideoKind),
            downloadSession: ScriptedSession(results: [])
        )
        #expect(vm.downloadState == .initial)
    }

    @Test func transitionsFromInitialThroughProgressToFinished() async throws {
        let destination = URL(fileURLWithPath: "/tmp/downloaded.mp4")
        let session = ScriptedSession(results: [
            .success(.progress(Progress(totalUnitCount: 100))),
            .success(.complete(destination))
        ])
        let vm = FileDownloadViewModel(
            with: SimpleDownloadable(url: requiredURL("https://cdn.example/a.mp4")),
            name: "Clip",
            ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: PlentyOfDiskSpace()),
            downloadSession: session
        )
        vm.download()
        try await waitUntil { vm.downloadState == .finished(destination) }
        #expect(vm.downloadState == .finished(destination))
    }

    @Test func insufficientSpaceMapsToRetryableStateAndAlertsDelegate() async throws {
        let info = InsufficientSpaceError(requiredBytes: 500, availableBytes: 100, reserveBytes: 100)
        let vm = FileDownloadViewModel(
            with: SimpleDownloadable(url: requiredURL("https://cdn.example/a.mp4")),
            name: "Clip",
            ensureFreeSpace: ThrowingEnsureFreeSpace(error: .insufficientSpace(info)),
            downloadSession: ScriptedSession(results: [])
        )
        let delegate = DelegateSpy()
        vm.delegate = delegate
        vm.lowerQualityWouldFit = true
        vm.download()
        try await waitUntil { vm.downloadState == .insufficientSpace(info) }
        #expect(delegate.insufficientSpaceCalls == 1)
        #expect(delegate.lastLowerQualityWouldFit == true)

        let retrySession = ScriptedSession(results: [.success(.complete(URL(fileURLWithPath: "/tmp/retry.mp4")))])
        let retryVM = FileDownloadViewModel(
            with: SimpleDownloadable(url: requiredURL("https://cdn.example/a.mp4")),
            name: "Clip",
            ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: PlentyOfDiskSpace()),
            downloadSession: retrySession
        )
        retryVM.download()
        try await waitUntil {
            if case .finished = retryVM.downloadState { return true }
            return false
        }
    }

    @Test func genericErrorMapsToErrorState() async throws {
        let vm = FileDownloadViewModel(
            with: SimpleDownloadable(url: requiredURL("https://cdn.example/a.mp4")),
            name: "Clip",
            ensureFreeSpace: ThrowingEnsureFreeSpace(error: .unsupportedVideoKind),
            downloadSession: ScriptedSession(results: [])
        )
        vm.download()
        try await waitUntil {
            if case .error = vm.downloadState { return true }
            return false
        }
    }

    @Test func httpFailureRowMessageMentionsStatus() {
        #expect(DownloadFailurePresentation.rowMessage(for: .httpStatus(404)).contains("404"))
        #expect(DownloadFailurePresentation.rowMessage(for: .httpStatus(403)).contains("403"))
    }

    @Test func refererFailureRowMessageIncludesHint() {
        let mapped = HLSDownloadErrorMapper.mapHTTPStatus(403, message: "forbidden")
        let message = DownloadFailurePresentation.rowMessage(for: mapped)
        #expect(message.contains(HLSDownloadMessages.failureRefererHint))
    }

    @Test func sessionFailureMapsToErrorState() async throws {
        let vm = FileDownloadViewModel(
            with: SimpleDownloadable(url: requiredURL("https://cdn.example/a.mp4")),
            name: "Clip",
            ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: PlentyOfDiskSpace()),
            downloadSession: ScriptedSession(results: [.failure(.networkError("offline"))])
        )
        vm.download()
        try await waitUntil {
            if case .error = vm.downloadState { return true }
            return false
        }
    }
}
