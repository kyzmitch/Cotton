import AVFoundation
import Darwin
import Foundation
import UIKit

/// Spike 9.1.4–9.1.5: download with `AVAssetDownloadURLSession`, then export ladder per spike-hls-strategy-a.md.
@MainActor
final class HLSDownloadRunner: NSObject, ObservableObject {
    static let testCookieValue = "spike_session=fixture"
    static let testUserAgent = "HLSSpikeTestUA/1.0"

    @Published private(set) var logLines: [String] = []
    @Published private(set) var lastDownloadedPackageURL: URL?

    var logText: String {
        logLines.joined(separator: "\n")
    }

    private var downloadSession: AVAssetDownloadURLSession?
    private var activeTask: AVAssetDownloadTask?
    private var downloadedPackageURL: URL?
    private var downloadedPackageRecursiveBytes: Int64 = 0
    private var chosenVariantLabel = "default"
    private var currentFixtureName = "unknown"
    private var continuation: CheckedContinuation<Void, Error>?

    func run(
        playlistURLString: String,
        variantPreference: VariantPreference,
        runExportLadder: Bool = false,
        tryAllExportRungs: Bool = false,
        downloadStore: DownloadedPackageStore
    ) async {
        logLines.removeAll()
        defer { persistLogToDocuments() }
        logDeviceInfo()
        append("variantPreference: \(variantPreference.label)")
        append("runExportLadder: \(runExportLadder)")
        append("tryAllExportRungs: \(tryAllExportRungs)")

        let trimmedURL = playlistURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedURL.lowercased().hasPrefix("https://") {
            append("REJECTED: use http:// not https:// (fixture server has no TLS; https causes NSURLError -1200)")
            return
        }

        guard let url = URL(string: trimmedURL) else {
            append("Invalid URL")
            return
        }
        append("Playlist: \(url.absoluteString)")
        currentFixtureName = fixtureName(for: url)
        logFixtureLabel(for: url)
        append("Cookie: \(Self.testCookieValue)")
        append("User-Agent: \(Self.testUserAgent)")

        do {
            try await download(from: url, variantPreference: variantPreference)
            append(String(
                format: "downloaded package size: %lld bytes (recursive)",
                downloadedPackageRecursiveBytes
            ))
            if let packageURL = downloadedPackageURL {
                lastDownloadedPackageURL = packageURL
                switch downloadStore.registerDownload(
                    packageURL: packageURL,
                    fixtureName: currentFixtureName,
                    variantLabel: chosenVariantLabel,
                    sizeBytes: downloadedPackageRecursiveBytes
                ) {
                case let .success(entry):
                    append("saved to Downloaded list (\(entry.fixtureName), \(entry.variantLabel))")
                    append("stored relative path: \(entry.relativePath)")
                    append("resolved path: \(entry.resolvedURL().path)")
                case let .failure(reason):
                    append("FAILED to save Downloaded list: \(reason)")
                }
            }
            if runExportLadder {
                try await exportDownloadedPackage(tryAllRungs: tryAllExportRungs)
            } else {
                append("export ladder skipped (toggle off)")
            }
            append("Done — use Play downloaded or the Downloaded list.")
        } catch {
            append("FAILED: \(error)")
            logNSErrorChain(error)
        }
    }

    func logLine(_ line: String) {
        append(line)
    }

    func persistLog() {
        persistLogToDocuments()
    }

    // MARK: - Download

    private func fixtureName(for url: URL) -> String {
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let fixture = SpikeFixture.allCases.first(where: { $0.rawValue == path }) {
            return fixture.label
        }
        return path
    }

    private func logFixtureLabel(for url: URL) {
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let fixture = SpikeFixture.allCases.first(where: { $0.rawValue == path }) {
            append("fixture: \(fixture.label) (\(fixture.rawValue))")
        } else {
            append("fixture path: /\(path)")
        }
    }

    private func logPlaylistVariants(for asset: AVURLAsset) async {
        do {
            let variants = try await asset.load(.variants)
            append("master variants: \(variants.count)")
            for (index, variant) in variants.enumerated() {
                if let attributes = variant.videoAttributes {
                    let width = Int(attributes.presentationSize.width.rounded())
                    let height = Int(attributes.presentationSize.height.rounded())
                    let bitrate = variant.peakBitRate ?? 0
                    append(String(
                        format: "  variant %d: %dx%d peakBitRate=%.0f",
                        index,
                        width,
                        height,
                        bitrate
                    ))
                } else {
                    append("  variant \(index): (no videoAttributes)")
                }
            }
        } catch {
            append("variants: could not load (\(error.localizedDescription))")
        }
    }
}

// MARK: - Download and export

extension HLSDownloadRunner {
    private func download(from url: URL, variantPreference: VariantPreference) async throws {
        guard let cookie = HTTPCookie(properties: [
            .domain: url.host ?? "localhost",
            .path: "/",
            .name: "spike_session",
            .value: "fixture",
            .version: 0
        ]) else {
            append("FAILED: could not create spike cookie")
            throw NSError(
                domain: "HLSSpike",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not create spike cookie"]
            )
        }

        let asset = AVURLAsset(url: url, options: [
            AVURLAssetHTTPCookiesKey: [cookie],
            AVURLAssetHTTPUserAgentKey: Self.testUserAgent
        ])
        await logPlaylistVariants(for: asset)

        let variants = (try? await asset.load(.variants)) ?? []
        let chosenVariant = variantPreference.pickVariant(from: variants)
        chosenVariantLabel = variantPreference.describeVariant(chosenVariant)
        if variants.isEmpty {
            append("chosen variant: default (no variants on playlist)")
        } else {
            append("chosen variant: \(chosenVariantLabel)")
        }

        let config = URLSessionConfiguration.background(withIdentifier: "com.cotton.hlsspike.download")
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.continuation = continuation
            let session = AVAssetDownloadURLSession(
                configuration: config,
                assetDownloadDelegate: self,
                delegateQueue: .main
            )
            downloadSession = session

            let assetTitle = "HLSSpike \(currentFixtureName)"
            let task: AVAssetDownloadTask?
            if let chosenVariant {
                let downloadConfiguration = AVAssetDownloadConfiguration(asset: asset, title: assetTitle)
                downloadConfiguration.primaryContentConfiguration.variantQualifiers = [
                    AVAssetVariantQualifier(variant: chosenVariant)
                ]
                task = session.makeAssetDownloadTask(downloadConfiguration: downloadConfiguration)
                append("Starting AVAssetDownloadTask (AVAssetDownloadConfiguration + variant qualifier) …")
            } else {
                task = session.makeAssetDownloadTask(
                    asset: asset,
                    assetTitle: assetTitle,
                    assetArtworkData: nil,
                    options: nil
                )
                append("Starting AVAssetDownloadTask (default media selection) …")
            }
            activeTask = task
            task?.resume()
        }
    }

    // MARK: - Export ladder

    private struct ExportRung {
        let number: Int
        let name: String
        let preset: String
        let fileType: AVFileType
        let fileExtension: String
        let buildsComposition: Bool
    }

    private static let exportRungs: [ExportRung] = [
        ExportRung(
            number: 1,
            name: "rung 1 — passthrough .mp4",
            preset: AVAssetExportPresetPassthrough,
            fileType: .mp4,
            fileExtension: "mp4",
            buildsComposition: false
        ),
        ExportRung(
            number: 2,
            name: "rung 2 — passthrough .mov",
            preset: AVAssetExportPresetPassthrough,
            fileType: .mov,
            fileExtension: "mov",
            buildsComposition: false
        ),
        ExportRung(
            number: 3,
            name: "rung 3 — passthrough composition",
            preset: AVAssetExportPresetPassthrough,
            fileType: .mov,
            fileExtension: "mov",
            buildsComposition: true
        ),
        ExportRung(
            number: 4,
            name: "rung 4 — re-encode HighestQuality .mp4",
            preset: AVAssetExportPresetHighestQuality,
            fileType: .mp4,
            fileExtension: "mp4",
            buildsComposition: false
        ),
    ]

    private func exportDownloadedPackage(tryAllRungs: Bool) async throws {
        guard let localURL = downloadedPackageURL else {
            append("No downloaded package URL after download")
            return
        }

        let asset = AVURLAsset(url: localURL)
        let exportable = try await asset.load(.isExportable)
        append("isExportable: \(exportable)")

        let compatiblePresets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        append("Compatible export presets: \(compatiblePresets.joined(separator: ", "))")

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let exportStamp = Int(Date().timeIntervalSince1970)
        var anySuccess = false
        var firstSuccessURL: URL?

        for rung in Self.exportRungs {
            let result = await attemptExportRung(
                rung,
                sourceAsset: asset,
                compatiblePresets: compatiblePresets,
                documents: documents,
                exportStamp: exportStamp
            )
            if case let .success(outputURL, outputBytes, _) = result {
                anySuccess = true
                logDiskUse(exportBytes: outputBytes)
                await inspectExportedFile(at: outputURL)
                if firstSuccessURL == nil {
                    firstSuccessURL = outputURL
                    playExportedFile(at: outputURL)
                }
                if !tryAllRungs {
                    append("Stopping after first successful rung (\(rung.name)).")
                    break
                }
            }
        }

        let rung5Result = await attemptReaderWriterRung(
            sourceURL: localURL,
            documents: documents,
            exportStamp: exportStamp
        )
        if case let .success(outputURL, outputBytes, _) = rung5Result {
            anySuccess = true
            logDiskUse(exportBytes: outputBytes)
            await inspectExportedFile(at: outputURL)
            await logPlayability(at: outputURL)
            if firstSuccessURL == nil {
                firstSuccessURL = outputURL
                playExportedFile(at: outputURL)
            }
        }

        if !anySuccess {
            append("All export rungs (1–5) failed.")
        } else if let url = firstSuccessURL {
            append("First successful export: \(url.lastPathComponent)")
        }
    }

    private enum ExportAttemptResult {
        case success(URL, Int64, TimeInterval)
        case failure
    }

    private func attemptExportRung(
        _ rung: ExportRung,
        sourceAsset: AVURLAsset,
        compatiblePresets: [String],
        documents: URL,
        exportStamp: Int
    ) async -> ExportAttemptResult {
        append("")
        append("--- \(rung.name) ---")
        append("preset: \(rung.preset)")
        append("outputFileType: \(rung.fileType.rawValue)")

        let exportAsset: AVAsset
        if rung.buildsComposition {
            do {
                exportAsset = try await buildComposition(from: sourceAsset)
                append("composition: built from source video+audio tracks, full duration")
            } catch {
                append("FAILED: could not build AVMutableComposition")
                logNSErrorChain(error)
                return .failure
            }
        } else {
            exportAsset = sourceAsset
        }

        let inCompatibleList = compatiblePresets.contains(rung.preset)
        append("in exportPresets(compatibleWith:): \(inCompatibleList)")

        let compatible = await determineExportCompatibility(
            preset: rung.preset,
            asset: exportAsset,
            fileType: rung.fileType
        )
        append("determineCompatibility(ofExportPreset:with:outputFileType:): \(compatible)")

        guard let exporter = AVAssetExportSession(asset: exportAsset, presetName: rung.preset) else {
            append("FAILED: could not create AVAssetExportSession")
            return .failure
        }
        exporter.outputFileType = rung.fileType

        let outputURL = documents.appendingPathComponent(
            "hlsspike-export-rung\(rung.number)-\(exportStamp).\(rung.fileExtension)"
        )
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }
        exporter.outputURL = outputURL
        append("output: \(outputURL.lastPathComponent)")

        let start = Date()
        append("export start: \(Self.isoTimestamp(start))")

        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            exporter.exportAsynchronously {
                done.resume()
            }
        }

        let end = Date()
        let duration = end.timeIntervalSince(start)
        append("export end: \(Self.isoTimestamp(end))")
        append(String(format: "export duration: %.2fs", duration))

        if let error = exporter.error {
            append("FAILED: export status=\(exporter.status.rawValue)")
            logNSErrorChain(error)
            return .failure
        }

        guard exporter.status == .completed else {
            append("FAILED: export status=\(exporter.status.rawValue) (no NSError)")
            return .failure
        }

        let size = Self.fileByteSize(at: outputURL)
        append("SUCCESS: \(outputURL.lastPathComponent) (\(size) bytes)")
        return .success(outputURL, size, duration)
    }

    private func buildComposition(from asset: AVAsset) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        let tracks = try await asset.load(.tracks)
        let duration = try await asset.load(.duration)
        let timeRange = CMTimeRange(start: .zero, duration: duration)

        for track in tracks {
            let mediaType = track.mediaType
            guard mediaType == .video || mediaType == .audio else { continue }
            guard let compositionTrack = composition.addMutableTrack(
                withMediaType: mediaType,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else {
                continue
            }
            try compositionTrack.insertTimeRange(timeRange, of: track, at: .zero)
        }
        return composition
    }

    private func determineExportCompatibility(
        preset: String,
        asset: AVAsset,
        fileType: AVFileType
    ) async -> Bool {
        await withCheckedContinuation { continuation in
            AVAssetExportSession.determineCompatibility(
                ofExportPreset: preset,
                with: asset,
                outputFileType: fileType
            ) { compatible in
                continuation.resume(returning: compatible)
            }
        }
    }

    // MARK: - Rung 5 (reader/writer remux)

    private func attemptReaderWriterRung(
        sourceURL: URL,
        documents: URL,
        exportStamp: Int
    ) async -> ExportAttemptResult {
        append("")
        append("--- rung 5 — AVAssetReader + AVAssetWriter remux ---")
        append("source: \(sourceURL.lastPathComponent)")

        let asset = AVURLAsset(url: sourceURL)
        let mp4Result = await remuxWithReaderWriter(
            asset: asset,
            fileType: .mp4,
            fileExtension: "mp4",
            documents: documents,
            exportStamp: exportStamp
        )
        if case .success = mp4Result {
            return mp4Result
        }

        append("rung 5: .mp4 remux failed, trying .mov …")
        return await remuxWithReaderWriter(
            asset: asset,
            fileType: .mov,
            fileExtension: "mov",
            documents: documents,
            exportStamp: exportStamp
        )
    }
}

// MARK: - Rung 5 (reader/writer remux)

extension HLSDownloadRunner {
    private struct RemuxTrackPipeline {
        let mediaType: AVMediaType
        let readerOutput: AVAssetReaderTrackOutput
        let writerInput: AVAssetWriterInput
        var sampleCount = 0
    }

    private func remuxWithReaderWriter(
        asset: AVURLAsset,
        fileType: AVFileType,
        fileExtension: String,
        documents: URL,
        exportStamp: Int
    ) async -> ExportAttemptResult {
        append("outputFileType: \(fileType.rawValue)")

        guard let tracks = await loadRemuxTracks(from: asset) else {
            return .failure
        }
        guard !tracks.isEmpty else {
            append("FAILED: no video or audio tracks on movpkg asset")
            return .failure
        }
        guard let reader = makeRemuxReader(for: asset) else {
            return .failure
        }
        guard let pipelines = await makeRemuxPipelines(tracks: tracks, reader: reader) else {
            return .failure
        }

        let outputURL = remuxOutputURL(
            documents: documents,
            exportStamp: exportStamp,
            fileExtension: fileExtension
        )
        guard let writer = makeRemuxWriter(
            outputURL: outputURL,
            fileType: fileType,
            pipelines: pipelines
        ) else {
            return .failure
        }

        let start = Date()
        append("remux start: \(Self.isoTimestamp(start))")
        guard startRemuxReading(reader) else {
            return .failure
        }

        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        let counters = RemuxSampleCounters(trackCount: pipelines.count)
        await copyRemuxSamples(pipelines: pipelines, writer: writer, counters: counters)

        let duration = Date().timeIntervalSince(start)
        await logRemuxCompletion(
            reader: reader,
            writer: writer,
            pipelines: pipelines,
            counters: counters,
            asset: asset,
            start: start,
            duration: duration
        )

        guard writer.status == .completed else {
            append("FAILED: writer did not complete")
            return .failure
        }

        let size = Self.fileByteSize(at: outputURL)
        append("SUCCESS: \(outputURL.lastPathComponent) (\(size) bytes)")
        return .success(outputURL, size, duration)
    }

    private func loadRemuxTracks(from asset: AVURLAsset) async -> [AVAssetTrack]? {
        do {
            let allTracks = try await asset.load(.tracks)
            let tracks = allTracks.filter { $0.mediaType == .video || $0.mediaType == .audio }
            append("tracks to remux: \(tracks.count) (video+audio)")
            return tracks
        } catch {
            append("FAILED: could not load tracks from movpkg asset")
            logNSErrorChain(error)
            return nil
        }
    }

    private func makeRemuxReader(for asset: AVURLAsset) -> AVAssetReader? {
        do {
            return try AVAssetReader(asset: asset)
        } catch {
            append("FAILED: AVAssetReader(asset:) threw: \(error)")
            logNSErrorChain(error)
            return nil
        }
    }

    private func makeRemuxPipelines(
        tracks: [AVAssetTrack],
        reader: AVAssetReader
    ) async -> [RemuxTrackPipeline]? {
        var pipelines: [RemuxTrackPipeline] = []
        for track in tracks {
            guard let pipeline = await makeRemuxPipeline(for: track, reader: reader) else {
                return nil
            }
            pipelines.append(pipeline)
        }
        return pipelines
    }

    private func makeRemuxPipeline(
        for track: AVAssetTrack,
        reader: AVAssetReader
    ) async -> RemuxTrackPipeline? {
        let readerOutput = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else {
            append("FAILED: reader.canAdd(track output) false for \(track.mediaType.rawValue)")
            append("reader.status: \(reader.status.rawValue)")
            if let error = reader.error {
                logNSErrorChain(error)
            }
            return nil
        }
        reader.add(readerOutput)

        let formatDescriptions: [CMFormatDescription]
        do {
            formatDescriptions = try await track.load(.formatDescriptions)
        } catch {
            append("FAILED: could not load formatDescriptions for \(track.mediaType.rawValue)")
            logNSErrorChain(error)
            return nil
        }
        guard let formatHint = formatDescriptions.first else {
            append("FAILED: track \(track.mediaType.rawValue) has no format description")
            return nil
        }

        let writerInput = AVAssetWriterInput(
            mediaType: track.mediaType,
            outputSettings: nil,
            sourceFormatHint: formatHint
        )
        writerInput.expectsMediaDataInRealTime = false
        return RemuxTrackPipeline(
            mediaType: track.mediaType,
            readerOutput: readerOutput,
            writerInput: writerInput
        )
    }

    private func remuxOutputURL(
        documents: URL,
        exportStamp: Int,
        fileExtension: String
    ) -> URL {
        let outputURL = documents.appendingPathComponent(
            "hlsspike-export-rung5-\(exportStamp).\(fileExtension)"
        )
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }
        append("output: \(outputURL.lastPathComponent)")
        return outputURL
    }

    private func makeRemuxWriter(
        outputURL: URL,
        fileType: AVFileType,
        pipelines: [RemuxTrackPipeline]
    ) -> AVAssetWriter? {
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: outputURL, fileType: fileType)
        } catch {
            append("FAILED: AVAssetWriter init threw: \(error)")
            logNSErrorChain(error)
            return nil
        }

        for pipeline in pipelines {
            guard writer.canAdd(pipeline.writerInput) else {
                append("FAILED: writer.canAdd(input) false for \(pipeline.mediaType.rawValue)")
                return nil
            }
            writer.add(pipeline.writerInput)
        }
        return writer
    }

    private func startRemuxReading(_ reader: AVAssetReader) -> Bool {
        guard reader.startReading() else {
            append("reader.status after startReading: \(reader.status.rawValue)")
            if let error = reader.error {
                append("reader.error after startReading:")
                logNSErrorChain(error)
            } else {
                append("reader.error after startReading: nil")
            }
            return false
        }
        append("reader.status after startReading: \(reader.status.rawValue)")
        if let error = reader.error {
            append("reader.error after startReading (non-fatal?):")
            logNSErrorChain(error)
        }
        return true
    }

    private func copyRemuxSamples(
        pipelines: [RemuxTrackPipeline],
        writer: AVAssetWriter,
        counters: RemuxSampleCounters
    ) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let queue = DispatchQueue(label: "com.cotton.hlsspike.remux")
            let group = DispatchGroup()

            for index in pipelines.indices {
                group.enter()
                let input = pipelines[index].writerInput
                let output = pipelines[index].readerOutput

                input.requestMediaDataWhenReady(on: queue) {
                    while input.isReadyForMoreMediaData {
                        guard let sampleBuffer = output.copyNextSampleBuffer() else {
                            input.markAsFinished()
                            group.leave()
                            return
                        }
                        if input.append(sampleBuffer) {
                            counters.increment(at: index)
                        } else {
                            input.markAsFinished()
                            group.leave()
                            return
                        }
                    }
                }
            }

            group.notify(queue: queue) {
                writer.finishWriting {
                    done.resume()
                }
            }
        }
    }

    private func logRemuxCompletion(
        reader: AVAssetReader,
        writer: AVAssetWriter,
        pipelines: [RemuxTrackPipeline],
        counters: RemuxSampleCounters,
        asset: AVURLAsset,
        start: Date,
        duration: TimeInterval
    ) async {
        let end = start.addingTimeInterval(duration)
        append("remux end: \(Self.isoTimestamp(end))")
        append(String(format: "remux duration: %.2fs", duration))

        append("reader.status at end: \(reader.status.rawValue)")
        if let error = reader.error {
            append("reader.error at end:")
            logNSErrorChain(error)
        } else {
            append("reader.error at end: nil")
        }

        append("writer.status at end: \(writer.status.rawValue)")
        if let error = writer.error {
            append("writer.error at end:")
            logNSErrorChain(error)
        } else {
            append("writer.error at end: nil")
        }

        for index in pipelines.indices {
            let pipeline = pipelines[index]
            append("track \(index) \(pipeline.mediaType.rawValue) samples: \(counters.count(at: index))")
        }

        if let assetDuration = try? await asset.load(.duration) {
            append(String(format: "source duration: %.3fs", assetDuration.seconds))
        }
    }

    private final class RemuxSampleCounters: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [Int]

        init(trackCount: Int) {
            counts = Array(repeating: 0, count: trackCount)
        }

        func increment(at index: Int) {
            lock.lock()
            counts[index] += 1
            lock.unlock()
        }

        func count(at index: Int) -> Int {
            lock.lock()
            defer { lock.unlock() }
            return counts[index]
        }
    }
}

// MARK: - Inspector

extension HLSDownloadRunner {

    private func inspectExportedFile(at url: URL) async {
        append("")
        append("--- inspector: \(url.lastPathComponent) ---")
        let asset = AVURLAsset(url: url)
        do {
            let duration = try await asset.load(.duration)
            append(String(format: "duration: %.3fs", duration.seconds))

            let tracks = try await asset.load(.tracks)
            var hasAudio = false
            for track in tracks {
                switch track.mediaType {
                case .video:
                    let size = try await track.load(.naturalSize)
                    let width = Int(size.width.rounded())
                    let height = Int(size.height.rounded())
                    append("video track: \(width)x\(height)")
                case .audio:
                    hasAudio = true
                default:
                    break
                }
            }
            append("has audio track: \(hasAudio)")
        } catch {
            append("inspector FAILED")
            logNSErrorChain(error)
        }
    }

    private func logPlayability(at url: URL) async {
        let asset = AVURLAsset(url: url)
        do {
            let playable = try await asset.load(.isPlayable)
            append("AVURLAsset.isPlayable: \(playable)")
        } catch {
            append("AVURLAsset.load(.isPlayable) FAILED")
            logNSErrorChain(error)
        }
    }

    private func playExportedFile(at url: URL) {
        let player = AVPlayer(playerItem: AVPlayerItem(url: url))
        player.play()
        append("AVPlayer play() called for \(url.lastPathComponent)")
    }

    // MARK: - Device / disk

    private func logDeviceInfo() {
        append("--- device ---")
        append("model: \(Self.deviceModelIdentifier())")
        append("system: \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        append("app build: \(shortVersion) (\(build))")
        #if targetEnvironment(simulator)
        append("simulator: true")
        #else
        append("simulator: false")
        #endif
    }

    private func logDiskUse(exportBytes: Int64) {
        let packageBytes = downloadedPackageRecursiveBytes
        let peakBytes = packageBytes + exportBytes
        append(String(
            format: "disk: movpkg=%lld bytes (recursive), export=%lld bytes, peak=%lld bytes",
            packageBytes,
            exportBytes,
            peakBytes
        ))
    }

    private static func deviceModelIdentifier() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { rawBuffer in
            let bytes = rawBuffer.map { UInt8($0) }
            if let zeroIndex = bytes.firstIndex(of: 0) {
                return String(decoding: bytes[..<zeroIndex], as: UTF8.self)
            }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    nonisolated private static func directoryAllocatedByteSize(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: keys),
                  values.isRegularFile == true else {
                continue
            }
            if let allocated = values.totalFileAllocatedSize {
                total += Int64(allocated)
            } else if let fileSize = values.fileSize {
                total += Int64(fileSize)
            }
        }
        return total
    }

    nonisolated private static func fileByteSize(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileSizeKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if let allocated = values.totalFileAllocatedSize {
            return Int64(allocated)
        }
        if let fileSize = values.fileSize {
            return Int64(fileSize)
        }
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    // MARK: - Logging

    private func append(_ line: String) {
        let stamped = "[\(Self.isoTimestamp())] \(line)"
        logLines.append(stamped)
        print(stamped)
    }

    private func logNSErrorChain(_ error: Error, indent: Int = 0) {
        let ns = error as NSError
        let prefix = String(repeating: "  ", count: indent)
        append("\(prefix)NSError domain=\(ns.domain) code=\(ns.code) \(ns.localizedDescription)")
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            logNSErrorChain(underlying, indent: indent + 1)
        }
    }

    private func persistLogToDocuments() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let filename = "hlsspike-log-\(Int(Date().timeIntervalSince1970)).txt"
        let logURL = documents.appendingPathComponent(filename)
        do {
            try logText.write(to: logURL, atomically: true, encoding: .utf8)
            append("Log saved to \(filename) (Files → On My iPhone → HLSSpike)")
        } catch {
            append("Could not save log file: \(error.localizedDescription)")
        }
    }

    private static func isoTimestamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withTime, .withColonSeparatorInTime]
        return formatter.string(from: date)
    }
}

// MARK: - AVAssetDownloadDelegate

extension HLSDownloadRunner: AVAssetDownloadDelegate {
    nonisolated func urlSession(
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
        let pct = expected > 0 ? (loaded / expected) * 100 : 0
        Task { @MainActor in
            self.append(String(format: "Progress %.1f%% (%.1fs / %.1fs)", pct, loaded, expected))
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        assetDownloadTask: AVAssetDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let path = location.path
        let directoryEntryBytes = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
        let recursiveBytes = Self.directoryAllocatedByteSize(at: location)
        Task { @MainActor in
            self.downloadedPackageURL = location
            self.downloadedPackageRecursiveBytes = recursiveBytes
            self.append("Download finished: \(path)")
            self.append("movpkg directory entry: \(directoryEntryBytes) bytes")
            self.append("movpkg recursive size: \(recursiveBytes) bytes")
            self.continuation?.resume()
            self.continuation = nil
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        Task { @MainActor in
            self.append("Task completed with error: \(error.localizedDescription)")
            self.continuation?.resume(throwing: error)
            self.continuation = nil
        }
    }
}
