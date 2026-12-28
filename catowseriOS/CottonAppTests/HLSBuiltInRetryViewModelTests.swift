import CoreBrowser
import CottonNetworking
import CottonPlugins
import CottonUseCases
import Foundation
import ReactiveSwift
import Testing
@testable import Cotton

@MainActor
@Suite
struct HLSBuiltInRetryViewModelTests {
    private final class StubSettings: DownloadPresentationSettingsReading {
        var engine: HLSDownloadEngine = .apple
        var retry: HLSBuiltInRetryPolicy = .automatic

        func askVideoQualityEnabled() async -> Bool { true }
        func videoQualityPreference() async -> VideoQualityPreference { .highest }
        func allowHLSInAppPlayback() async -> Bool { true }
        func hlsDownloadEngine() async -> HLSDownloadEngine { engine }
        func hlsBuiltInRetryPolicy() async -> HLSBuiltInRetryPolicy { retry }
    }

    @MainActor
    private final class StubContext: DownloadContextProviding, @unchecked Sendable {
        func requestHeaders(forMediaURL mediaURL: URL, pageURL: URL?) async -> [String: String] {
            [
                "Referer": pageURL?.absoluteString ?? "",
                "User-Agent": "CottonTest/1.0"
            ]
        }
    }

    private final class RecordingUseCase: DownloadVideoSourceUseCase, @unchecked Sendable {
        var engines: [HLSDownloadEngine] = []
        var results: [HLSDownloadEngine: Result<URL, DownloadError>] = [:]

        func qualityOptions(
            for source: DetectedVideoSource,
            configured: ConfiguredDownload,
            durationSeconds: Double?
        ) async throws -> [VideoQualityOption] {
            []
        }

        func peakDiskUse(for source: DetectedVideoSource, probedSizeBytes: Int?) -> Int64? { nil }

        func peakDiskUse(
            for source: DetectedVideoSource,
            configured: ConfiguredDownload,
            probedSizeBytes: Int?
        ) -> Int64? { nil }

        func startDownload(
            source: DetectedVideoSource,
            configured: ConfiguredDownload,
            probedSizeBytes: Int?,
            session: DownloadSessioning
        ) throws -> FileDownloadProducer {
            try startDownload(
                source: source,
                configured: configured,
                probedSizeBytes: probedSizeBytes,
                session: session,
                hlsEngine: .apple
            )
        }

        func startDownload(
            source: DetectedVideoSource,
            configured: ConfiguredDownload,
            probedSizeBytes: Int?,
            session: DownloadSessioning,
            hlsEngine: HLSDownloadEngine
        ) throws -> FileDownloadProducer {
            engines.append(hlsEngine)
            let result = results[hlsEngine] ?? .failure(.networkError("missing stub"))
            return FileDownloadProducer { observer, _ in
                switch result {
                case .success(let url):
                    observer.send(value: .complete(url))
                    observer.sendCompleted()
                case .failure(let error):
                    observer.send(error: error)
                }
            }
        }
    }

    private struct PlentyOfDiskSpace: DiskSpaceProviding {
        func availableCapacityBytes() -> AvailableDiskSpace { .known(10_000_000_000) }
    }

    private struct IdleSession: DownloadSessioning {
        func download(_ file: Downloadable) -> FileDownloadProducer {
            FileDownloadProducer { observer, _ in observer.sendCompleted() }
        }

        func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer {
            RemoteFileInfoProducer { observer, _ in observer.sendCompleted() }
        }
    }

    private func hlsSource() -> DetectedVideoSource {
        DetectedVideoSource(
            url: URL(string: "https://cdn.example/vod.m3u8") ?? URL(fileURLWithPath: "/"),
            kind: .hls,
            pageURL: URL(string: "https://example.com/watch"),
            via: ["dom"]
        )
    }

    private func makeViewModel(
        settings: StubSettings,
        useCase: RecordingUseCase
    ) -> FileDownloadViewModel {
        FileDownloadViewModel(
            with: hlsSource(),
            name: "Clip",
            videoSource: hlsSource(),
            contextProvider: StubContext(),
            downloadUseCase: useCase,
            ensureFreeSpace: EnsureFreeSpaceUseCaseImpl(diskSpace: PlentyOfDiskSpace()),
            downloadSession: IdleSession(),
            settings: settings
        )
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

    @Test func tapReadsBuiltInEngineAndWritesDocumentsFile() async throws {
        let settings = StubSettings()
        settings.engine = .builtIn
        let useCase = RecordingUseCase()
        let output = URL(fileURLWithPath: "/tmp/builtin.mp4")
        useCase.results[.builtIn] = .success(output)
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil { vm.downloadState == .finished(output) }
        #expect(useCase.engines == [.builtIn])
    }

    @Test func tapReadsAppleEngineAndKeepsMovpkgPath() async throws {
        let settings = StubSettings()
        settings.engine = .apple
        settings.retry = .ask
        let useCase = RecordingUseCase()
        let output = URL(fileURLWithPath: "/tmp/apple.movpkg", isDirectory: true)
        useCase.results[.apple] = .success(output)
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil { vm.downloadState == .finished(output) }
        #expect(useCase.engines == [.apple])
    }

    @Test func automaticRetryStartsBuiltInAfterAppleFailure() async throws {
        let settings = StubSettings()
        settings.engine = .apple
        settings.retry = .automatic
        let useCase = RecordingUseCase()
        let output = URL(fileURLWithPath: "/tmp/retry.mp4")
        useCase.results[.apple] = .failure(.networkError("cdn failed"))
        useCase.results[.builtIn] = .success(output)
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil { vm.downloadState == .finished(output) }
        #expect(useCase.engines == [.apple, .builtIn])
    }

    @Test func askPolicyOffersBuiltInWithoutStartingIt() async throws {
        let settings = StubSettings()
        settings.engine = .apple
        settings.retry = .ask
        let useCase = RecordingUseCase()
        useCase.results[.apple] = .failure(.networkError("cdn failed"))
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil {
            if case .errorOfferingBuiltInRetry = vm.downloadState { return true }
            return false
        }
        #expect(useCase.engines == [.apple])
        useCase.results[.builtIn] = .success(URL(fileURLWithPath: "/tmp/asked.mp4"))
        vm.retryWithBuiltInDownloader()
        try await waitUntil {
            if case .finished = vm.downloadState { return true }
            return false
        }
        #expect(useCase.engines == [.apple, .builtIn])
    }

    @Test func cancelSkipsBuiltInRetry() async throws {
        let settings = StubSettings()
        settings.retry = .automatic
        let useCase = RecordingUseCase()
        useCase.results[.apple] = .failure(.networkError(URLError(.cancelled).localizedDescription))
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil {
            if case .error = vm.downloadState { return true }
            return false
        }
        #expect(useCase.engines == [.apple])
    }

    @Test func sharedRefusalSkipsBuiltInRetry() async throws {
        let settings = StubSettings()
        settings.retry = .automatic
        let useCase = RecordingUseCase()
        useCase.results[.apple] = .failure(.hlsRefused(.livePlaylist))
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil {
            if case .error = vm.downloadState { return true }
            return false
        }
        #expect(useCase.engines == [.apple])
    }

    @Test func builtInFailureDoesNotStartAnotherAttempt() async throws {
        let settings = StubSettings()
        settings.retry = .automatic
        let useCase = RecordingUseCase()
        useCase.results[.apple] = .failure(.networkError("cdn failed"))
        useCase.results[.builtIn] = .failure(.networkError("built-in failed"))
        let vm = makeViewModel(settings: settings, useCase: useCase)
        vm.download()
        try await waitUntil {
            if case .error = vm.downloadState { return true }
            return false
        }
        #expect(useCase.engines == [.apple, .builtIn])
    }
}
