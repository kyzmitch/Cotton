//
//  VideoDownloadRowViewModel.swift
//  catowser
//

import CottonNetworking
import CottonPlugins
import CottonUseCases
import Foundation
import UIKit

@MainActor
final class VideoDownloadRowViewModel {
    let source: DetectedVideoSource
    let fileDownloadViewModel: FileDownloadViewModel

    var onPresentationUpdate: (() -> Void)?

    private let downloadUseCase: DownloadVideoSourceUseCase
    private let contextProvider: DownloadContextProviding
    private let settings: DownloadPresentationSettingsReading
    private let diskSpace: DiskSpaceProviding

    private var probeTask: Task<Void, Never>?
    private(set) var qualityOptions: [VideoQualityOption]?
    private(set) var probeFailureCount = 0

    init(
        source: DetectedVideoSource,
        presentationTitle: String,
        downloadUseCase: DownloadVideoSourceUseCase = VideoDownloadDependencies.downloadUseCase,
        contextProvider: DownloadContextProviding = VideoDownloadDependencies.contextProvider,
        settings: DownloadPresentationSettingsReading = FeatureManagerDownloadSettings.shared,
        diskSpace: DiskSpaceProviding = VideoDownloadDependencies.diskSpaceProvider,
        ensureFreeSpace: EnsureFreeSpaceUseCase = VideoDownloadDependencies.ensureFreeSpace,
        downloadSession: DownloadSessioning = VideoDownloadDependencies.downloadSession,
        completedOfflinePackageURL: (DetectedVideoSource) -> URL? = {
            VideoDownloadDependencies.completedOfflinePackageURL(for: $0)
        }
    ) {
        self.source = source
        self.downloadUseCase = downloadUseCase
        self.contextProvider = contextProvider
        self.settings = settings
        self.diskSpace = diskSpace
        fileDownloadViewModel = FileDownloadViewModel(
            with: source,
            name: presentationTitle,
            videoSource: source,
            contextProvider: contextProvider,
            downloadUseCase: downloadUseCase,
            ensureFreeSpace: ensureFreeSpace,
            downloadSession: downloadSession
        )
        if source.kind == .hls, let packageURL = completedOfflinePackageURL(source) {
            fileDownloadViewModel.restoreFinishedState(packageURL)
        }
    }

    func beginQualityProbeIfNeeded() {
        guard source.kind == .hls else { return }
        guard probeTask == nil else { return }
        probeTask = Task { [weak self] in
            guard let self else { return }
            let result = await performQualityProbe()
            switch result {
            case .success(let options):
                qualityOptions = options
                probeFailureCount = 0
            case .failure:
                probeFailureCount += 1
                qualityOptions = nil
            }
            onPresentationUpdate?()
        }
    }

    func qualityRangeSubtitle(kindLabel: String) -> String? {
        qualityOptions?.qualityRangeSubtitle(kindLabel: kindLabel)
    }

    func configureDownloadButton(_ button: UIButton) {
        guard source.kind == .hls else {
            button.menu = nil
            button.showsMenuAsPrimaryAction = false
            return
        }
        button.menu = makeDownloadMenu()
        Task { await refreshMenuPrimaryAction(on: button) }
    }

    func refreshDownloadButton(_ button: UIButton) async {
        guard source.kind == .hls else { return }
        button.menu = makeDownloadMenu()
        await refreshMenuPrimaryAction(on: button)
    }

    func handlePrimaryDownloadTap() {
        Task { await handlePrimaryDownloadTapAsync() }
    }

    func lowerQualityWouldFit(defaultOption: VideoQualityOption, options: [VideoQualityOption], headers: [String: String]) -> Bool {
        guard !optionFitsFreeSpace(option: defaultOption, headers: headers) else { return false }
        guard let defaultIndex = options.firstIndex(of: defaultOption) else { return false }
        let lowerOptions = options.suffix(from: options.index(after: defaultIndex))
        return lowerOptions.contains { optionFitsFreeSpace(option: $0, headers: headers) }
    }

    private func performQualityProbe() async -> Result<[VideoQualityOption], Error> {
        do {
            let headers = await contextProvider.requestHeaders(
                forMediaURL: source.url,
                pageURL: source.pageURL
            )
            let configured = ConfiguredDownload(base: source, requestHeaders: headers)
            let options = try await downloadUseCase.qualityOptions(
                for: source,
                configured: configured,
                durationSeconds: source.durationSeconds
            )
            return .success(options)
        } catch {
            return .failure(error)
        }
    }

    private func ensureProbeResult(retryIfFailed: Bool) async -> Result<[VideoQualityOption], Error> {
        if let qualityOptions {
            return .success(qualityOptions)
        }
        if let probeTask {
            await probeTask.value
            if let qualityOptions {
                return .success(qualityOptions)
            }
            guard retryIfFailed else {
                return .failure(DownloadError.networkError("quality probe failed"))
            }
            self.probeTask = nil
        }
        beginQualityProbeIfNeeded()
        if let probeTask {
            await probeTask.value
            if let qualityOptions {
                return .success(qualityOptions)
            }
            return .failure(DownloadError.networkError("quality probe failed"))
        }
        return .failure(DownloadError.networkError("quality probe unavailable"))
    }

    private func handlePrimaryDownloadTapAsync() async {
        let askEnabled = await settings.askVideoQualityEnabled()
        let probeResult = await ensureProbeResult(retryIfFailed: true)
        switch probeResult {
        case .success(let options):
            guard options.count >= 2, !askEnabled else {
                if options.count == 1 {
                    await startDownload(chosenQuality: options[0], options: options)
                } else {
                    await startDownload(chosenQuality: nil, options: options)
                }
                return
            }
            let preference = await settings.videoQualityPreference()
            guard let defaultOption = options.defaultOption(for: preference) else { return }
            await startDownload(chosenQuality: defaultOption, options: options)
        case .failure(let error):
            if probeFailureCount >= 2 {
                let mapped = (error as? DownloadError) ?? .networkError(String(describing: error))
                fileDownloadViewModel.reportFailure(mapped)
            }
            onPresentationUpdate?()
        }
    }

    private func makeDownloadMenu() -> UIMenu {
        let deferred = UIDeferredMenuElement.uncached { [weak self] completion in
            guard let self else {
                completion([])
                return
            }
            Task { @MainActor in
                completion(await self.buildMenuElements())
            }
        }
        return UIMenu(children: [deferred])
    }

    private func buildMenuElements() async -> [UIMenuElement] {
        let probeResult = await ensureProbeResult(retryIfFailed: true)
        guard case .success(let options) = probeResult, options.count >= 2 else {
            return []
        }
        let preference = await settings.videoQualityPreference()
        guard let defaultOption = options.defaultOption(for: preference) else { return [] }
        let headers = await contextProvider.requestHeaders(
            forMediaURL: source.url,
            pageURL: source.pageURL
        )
        return options.map { option in
            let fits = optionFitsFreeSpace(option: option, headers: headers)
            let action = UIAction(
                title: option.menuTitle,
                subtitle: option.menuSubtitle(fitsFreeSpace: fits),
                state: option == defaultOption ? .on : .off
            ) { [weak self] _ in
                Task { @MainActor in
                    await self?.startDownload(chosenQuality: option, options: options)
                }
            }
            return action
        }
    }

    private func refreshMenuPrimaryAction(on button: UIButton) async {
        let askEnabled = await settings.askVideoQualityEnabled()
        let options: [VideoQualityOption]
        if let qualityOptions {
            options = qualityOptions
        } else if case .success(let probed) = await ensureProbeResult(retryIfFailed: false) {
            options = probed
        } else {
            options = []
        }
        let offersMenu = source.kind == .hls && options.count >= 2
        button.showsMenuAsPrimaryAction = offersMenu && askEnabled
    }

    private func startDownload(chosenQuality: VideoQualityOption?, options: [VideoQualityOption]) async {
        let preference = await settings.videoQualityPreference()
        let resolvedOptions = options.isEmpty ? (qualityOptions ?? []) : options
        let defaultOption = resolvedOptions.defaultOption(for: preference)
        let target = chosenQuality ?? defaultOption
        if let target, let defaultOption {
            let headers = await contextProvider.requestHeaders(
                forMediaURL: source.url,
                pageURL: source.pageURL
            )
            let askEnabled = await settings.askVideoQualityEnabled()
            if !askEnabled {
                fileDownloadViewModel.lowerQualityWouldFit = lowerQualityWouldFit(
                    defaultOption: defaultOption,
                    options: resolvedOptions,
                    headers: headers
                )
            } else {
                fileDownloadViewModel.lowerQualityWouldFit = false
            }
        }
        fileDownloadViewModel.download(chosenQuality: target)
    }

    private func optionFitsFreeSpace(option: VideoQualityOption, headers: [String: String]) -> Bool {
        let configured = ConfiguredDownload(
            base: source,
            requestHeaders: headers,
            chosenVideoQuality: option
        )
        guard let required = downloadUseCase.peakDiskUse(
            for: source,
            configured: configured,
            probedSizeBytes: nil
        ) else {
            return true
        }
        let reserve = InsufficientSpaceError.reserveBytes
        switch diskSpace.availableCapacityBytes() {
        case .unknown:
            return true
        case .known(let available):
            return available >= required + reserve
        }
    }
}
