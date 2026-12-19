//
//  VideoDownloadRowViewModelTests.swift
//  CottonAppTests
//

import CoreBrowser
import CottonNetworking
import CottonPlugins
import CottonUseCases
import Foundation
import Testing
@testable import Cotton

@MainActor
@Suite
struct VideoDownloadRowViewModelTests {
    private final class StubSettings: DownloadPresentationSettingsReading {
        var askEnabled = true
        var preference: VideoQualityPreference = .highest
        var allowHLS = true

        func askVideoQualityEnabled() async -> Bool { askEnabled }
        func videoQualityPreference() async -> VideoQualityPreference { preference }
        func allowHLSInAppPlayback() async -> Bool { allowHLS }
        func hlsDownloadEngine() async -> HLSDownloadEngine { .apple }
        func hlsBuiltInRetryPolicy() async -> HLSBuiltInRetryPolicy { .automatic }
    }

    @MainActor
    private final class StubContext: DownloadContextProviding, @unchecked Sendable {
        func requestHeaders(forMediaURL mediaURL: URL, pageURL: URL?) async -> [String: String] { [:] }
    }

    private struct StubDiskSpace: DiskSpaceProviding {
        let available: Int64

        func availableCapacityBytes() -> AvailableDiskSpace { .known(available) }
    }

    private final class StubUseCase: DownloadVideoSourceUseCase, @unchecked Sendable {
        var optionsToReturn: [VideoQualityOption] = []
        var qualityCalls = 0

        func qualityOptions(
            for source: DetectedVideoSource,
            configured: ConfiguredDownload,
            durationSeconds: Double?
        ) async throws -> [VideoQualityOption] {
            qualityCalls += 1
            return optionsToReturn
        }

        func peakDiskUse(for source: DetectedVideoSource, probedSizeBytes: Int?) -> Int64? { nil }

        func peakDiskUse(
            for source: DetectedVideoSource,
            configured: ConfiguredDownload,
            probedSizeBytes: Int?
        ) -> Int64? {
            configured.chosenVideoQuality?.estimatedBytes
        }

        func startDownload(
            source: DetectedVideoSource,
            configured: ConfiguredDownload,
            probedSizeBytes: Int?,
            session: DownloadSessioning
        ) throws -> FileDownloadProducer {
            throw DownloadError.unsupportedVideoKind
        }
    }

    private func requiredURL(_ string: String) -> URL {
        guard let url = URL(string: string) else {
            Issue.record("invalid URL: \(string)")
            return URL(fileURLWithPath: "/invalid")
        }
        return url
    }

    private func hlsSource() -> DetectedVideoSource {
        DetectedVideoSource(
            url: requiredURL("https://cdn.example/master.m3u8"),
            kind: .hls,
            pageURL: requiredURL("https://example.com/watch"),
            via: ["dom"],
            durationSeconds: 600
        )
    }

    private func sampleOptions() -> [VideoQualityOption] {
        [
            VideoQualityOption(
                id: "1080", variantIndex: 2, peakBitRate: 5_000_000, averageBitRate: 4_500_000,
                resolution: .init(width: 1920, height: 1080), frameRate: 30, codecs: nil,
                estimatedBytes: 900_000_000
            ),
            VideoQualityOption(
                id: "360", variantIndex: 0, peakBitRate: 800_000, averageBitRate: 700_000,
                resolution: .init(width: 640, height: 360), frameRate: 30, codecs: nil,
                estimatedBytes: 120_000_000
            )
        ]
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
    Issue.record("Timed out waiting for row view-model")
  }

    @Test func qualityProbeIsMemoised() async throws {
        let useCase = StubUseCase()
        useCase.optionsToReturn = sampleOptions()
        let rowVM = VideoDownloadRowViewModel(
            source: hlsSource(),
            presentationTitle: "Clip-1",
            downloadUseCase: useCase,
            contextProvider: StubContext(),
            settings: StubSettings(),
            diskSpace: StubDiskSpace(available: 10_000_000_000)
        )
        rowVM.beginQualityProbeIfNeeded()
        rowVM.beginQualityProbeIfNeeded()
        try await waitUntil { rowVM.qualityOptions != nil }
        #expect(useCase.qualityCalls == 1)
    }

    @Test func qualityRangeSubtitleUsesLowAndHighHeights() async throws {
        let useCase = StubUseCase()
        useCase.optionsToReturn = sampleOptions()
        let rowVM = VideoDownloadRowViewModel(
            source: hlsSource(),
            presentationTitle: "Clip-1",
            downloadUseCase: useCase,
            contextProvider: StubContext(),
            settings: StubSettings(),
            diskSpace: StubDiskSpace(available: 10_000_000_000)
        )
        rowVM.beginQualityProbeIfNeeded()
        try await waitUntil { rowVM.qualityOptions != nil }
        let label = rowVM.qualityRangeSubtitle(kindLabel: "HLS")
        #expect(label == "HLS · 360p–1080p")
    }

    @Test func lowerQualityWouldFitWhenDefaultIsTooLarge() {
        let useCase = StubUseCase()
        let options = sampleOptions()
        let rowVM = VideoDownloadRowViewModel(
            source: hlsSource(),
            presentationTitle: "Clip-1",
            downloadUseCase: useCase,
            contextProvider: StubContext(),
            settings: StubSettings(),
            diskSpace: StubDiskSpace(available: 250_000_000)
        )
        guard let defaultOption = options.first else {
            Issue.record("missing default option")
            return
        }
        let fits = rowVM.lowerQualityWouldFit(
            defaultOption: defaultOption,
            options: options,
            headers: [:]
        )
        #expect(fits == true)
    }

    @Test func progressiveSourceSkipsQualityProbe() {
        let useCase = StubUseCase()
        let source = DetectedVideoSource(
            url: requiredURL("https://cdn.example/a.mp4"),
            kind: .progressive,
            pageURL: requiredURL("https://example.com/watch"),
            via: ["dom"]
        )
        let rowVM = VideoDownloadRowViewModel(
            source: source,
            presentationTitle: "Clip-1",
            downloadUseCase: useCase,
            contextProvider: StubContext(),
            settings: StubSettings(),
            diskSpace: StubDiskSpace(available: 10_000_000_000)
        )
        rowVM.beginQualityProbeIfNeeded()
        #expect(useCase.qualityCalls == 0)
    }

    @Test func menuFormattingMarksDefaultAndInsufficientSpace() {
        let options = sampleOptions()
        guard let defaultOption = options.first else {
            Issue.record("missing default option")
            return
        }
        let title = defaultOption.menuTitle
        #expect(title.contains("1080"))
        let subtitle = defaultOption.menuSubtitle(fitsFreeSpace: false)
        #expect(subtitle?.contains("Not enough space") == true)
    }

    @Test func secondProbeFailureSurfacesRowError() async throws {
        let useCase = StubUseCase()
        useCase.optionsToReturn = []
        final class FailingUseCase: DownloadVideoSourceUseCase, @unchecked Sendable {
            func qualityOptions(
                for source: DetectedVideoSource,
                configured: ConfiguredDownload,
                durationSeconds: Double?
            ) async throws -> [VideoQualityOption] {
                throw DownloadError.networkError("offline")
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
                throw DownloadError.unsupportedVideoKind
            }
        }
        let rowVM = VideoDownloadRowViewModel(
            source: hlsSource(),
            presentationTitle: "Clip-1",
            downloadUseCase: FailingUseCase(),
            contextProvider: StubContext(),
            settings: StubSettings(),
            diskSpace: StubDiskSpace(available: 10_000_000_000)
        )
        rowVM.beginQualityProbeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        rowVM.handlePrimaryDownloadTap()
        try await Task.sleep(for: .milliseconds(100))
        rowVM.handlePrimaryDownloadTap()
        try await waitUntil {
            if case .error = rowVM.fileDownloadViewModel.downloadState { return true }
            return false
        }
    }
}