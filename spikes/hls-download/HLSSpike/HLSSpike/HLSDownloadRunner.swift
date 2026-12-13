import AVFoundation
import Foundation

/// Spike 9.1.4–9.1.5: download with `AVAssetDownloadURLSession`, then first passthrough export to `.mp4`.
@MainActor
final class HLSDownloadRunner: NSObject, ObservableObject {
    static let testCookieValue = "spike_session=fixture"
    static let testUserAgent = "HLSSpikeTestUA/1.0"

  @Published private(set) var logLines: [String] = []

    var logText: String {
        logLines.joined(separator: "\n")
    }

    private var downloadSession: AVAssetDownloadURLSession?
    private var activeTask: AVAssetDownloadTask?
    private var downloadedPackageURL: URL?
    private var continuation: CheckedContinuation<Void, Error>?

    func run(playlistURLString: String) async {
        logLines.removeAll()
        defer { persistLogToDocuments() }
        guard let url = URL(string: playlistURLString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            append("Invalid URL")
            return
        }
        append("Playlist: \(url.absoluteString)")
        append("Cookie: \(Self.testCookieValue)")
        append("User-Agent: \(Self.testUserAgent)")

        do {
            try await download(from: url)
            try await exportDownloadedPackage()
            append("Done — check Documents in Files app.")
        } catch {
            append("FAILED: \(error)")
            logNSError(error)
        }
    }

    private func download(from url: URL) async throws {
        let cookie = HTTPCookie(properties: [
            .domain: url.host ?? "localhost",
            .path: "/",
            .name: "spike_session",
            .value: "fixture",
            .version: 0,
        ])!

        let asset = AVURLAsset(url: url, options: [
            AVURLAssetHTTPCookiesKey: [cookie],
            AVURLAssetHTTPUserAgentKey: Self.testUserAgent,
        ])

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

            let task = session.makeAssetDownloadTask(
                asset: asset,
                assetTitle: "HLSSpike smoke",
                assetArtworkData: nil,
                options: nil
            )
            activeTask = task
            append("Starting AVAssetDownloadTask …")
            task?.resume()
        }
    }

    private func exportDownloadedPackage() async throws {
        guard let localURL = downloadedPackageURL else {
            append("No downloaded package URL after download")
            return
        }
        let asset = AVURLAsset(url: localURL)
        let exportable = try await asset.load(.isExportable)
        append("isExportable: \(exportable)")

        let presets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        append("Compatible export presets: \(presets.joined(separator: ", "))")

        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            append("Could not create AVAssetExportSession (passthrough)")
            return
        }
        exporter.outputFileType = .mp4

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let outputURL = documents.appendingPathComponent("hlsspike-export-\(Int(Date().timeIntervalSince1970)).mp4")
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        exporter.outputURL = outputURL
        append("Exporting to \(outputURL.lastPathComponent) …")

        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            exporter.exportAsynchronously {
                done.resume()
            }
        }

        if let error = exporter.error {
            append("Export error: \(error.localizedDescription)")
            logNSError(error)
            return
        }
        append("Export status: \(exporter.status.rawValue)")
        if exporter.status == .completed {
            let size = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int64) ?? 0
            append("Exported \(outputURL.lastPathComponent) (\(size) bytes)")
            let playerItem = AVPlayerItem(url: outputURL)
            let player = AVPlayer(playerItem: playerItem)
            player.play()
            append("AVPlayer play() called for exported file.")
        }
    }

    private func append(_ line: String) {
        let stamped = "[\(Self.timestamp())] \(line)"
        logLines.append(stamped)
        print(stamped)
    }

    private func logNSError(_ error: Error) {
        let ns = error as NSError
        append("NSError domain=\(ns.domain) code=\(ns.code)")
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            append("  underlying domain=\(underlying.domain) code=\(underlying.code)")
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

    private static func timestamp() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withTime, .withColonSeparatorInTime]
        return formatter.string(from: Date())
    }
}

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
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
        Task { @MainActor in
            self.downloadedPackageURL = location
            self.append("Download finished: \(path) (\(size) bytes)")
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