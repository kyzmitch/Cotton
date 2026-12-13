import AVFoundation
import AVKit
import Foundation
import SwiftUI
import UIKit

@MainActor
final class OfflinePlaybackSession: ObservableObject {
    @Published var player: AVPlayer?
    @Published var isPresentingPlayer = false

    private var statusObservation: NSKeyValueObservation?
    private var accessLogTimer: Timer?
    private var logHandler: ((String) -> Void)?

    func play(packageURL: URL, log: @escaping (String) -> Void) async {
        logHandler = log
        log("")
        log("--- offline playback: \(packageURL.lastPathComponent) ---")

        let asset = AVURLAsset(url: packageURL)
        if let cache = asset.assetCache {
            log("assetCache.isPlayableOffline: \(cache.isPlayableOffline)")
        } else {
            log("assetCache: nil")
        }

        await logAssetMediaSelection(asset: asset, log: log)

        let playerItem = AVPlayerItem(asset: asset)
        observePlayerItem(playerItem, log: log)

        let avPlayer = AVPlayer(playerItem: playerItem)
        player = avPlayer
        isPresentingPlayer = true
        avPlayer.play()
        log("AVPlayer.play() called on downloaded package")

        await waitForPlayerItemReady(playerItem, log: log)
        await logPlayerItemDetails(playerItem, asset: asset, log: log)
        logAccessAndErrorLogs(playerItem, log: log)
        startAccessLogPolling(playerItem, log: log)
    }

    func dismissPlayer() {
        accessLogTimer?.invalidate()
        accessLogTimer = nil
        statusObservation?.invalidate()
        statusObservation = nil
        player?.pause()
        player = nil
        isPresentingPlayer = false
        logHandler = nil
    }

    private func observePlayerItem(_ playerItem: AVPlayerItem, log: @escaping (String) -> Void) {
        statusObservation?.invalidate()
        statusObservation = playerItem.observe(\.status, options: [.new, .initial]) { item, _ in
            Task { @MainActor in
                log("AVPlayerItem.status: \(Self.statusLabel(item.status))")
                if let error = item.error {
                    log("AVPlayerItem.error:")
                    Self.logNSErrorChain(error, log: log)
                }
            }
        }
    }

    private func waitForPlayerItemReady(_ playerItem: AVPlayerItem, log: @escaping (String) -> Void) async {
        for _ in 0 ..< 50 {
            if playerItem.status != .unknown {
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        log("AVPlayerItem.status (settled): \(Self.statusLabel(playerItem.status))")
    }

    private func logPlayerItemDetails(
        _ playerItem: AVPlayerItem,
        asset: AVURLAsset,
        log: @escaping (String) -> Void
    ) async {
        let size = playerItem.presentationSize
        if size.width > 0, size.height > 0 {
            log(String(
                format: "presentationSize: %.0fx%.0f",
                size.width,
                size.height
            ))
        } else {
            log("presentationSize: \(size.width)x\(size.height)")
        }

        let duration = playerItem.duration
        if duration.isNumeric {
            log(String(format: "duration: %.3fs", duration.seconds))
        }

        var videoTracks = 0
        var audioTracks = 0
        for track in playerItem.tracks {
            guard let mediaType = track.assetTrack?.mediaType else { continue }
            switch mediaType {
            case .video:
                videoTracks += 1
                if let assetTrack = track.assetTrack {
                    let naturalSize = (try? await assetTrack.load(.naturalSize)) ?? .zero
                    log(String(
                        format: "playerItem video track: enabled=%@ %.0fx%.0f",
                        track.isEnabled ? "true" : "false",
                        naturalSize.width,
                        naturalSize.height
                    ))
                }
            case .audio:
                audioTracks += 1
                log("playerItem audio track: enabled=\(track.isEnabled)")
            default:
                break
            }
        }
        log("playerItem tracks: video=\(videoTracks) audio=\(audioTracks)")

        if let audioGroup = await Self.loadMediaSelectionGroup(asset: asset, characteristic: .audible) {
            let selected = asset.preferredMediaSelection
            let audibleOption = selected.selectedMediaOption(in: audioGroup)
            if let option = audibleOption {
                log("audible media selection: \(option.displayName)")
            } else {
                log("audible media selection: (none)")
            }
            log("audible media options count: \(audioGroup.options.count)")
        } else {
            log("audible media selection group: unavailable")
        }
    }

    private func logAssetMediaSelection(asset: AVURLAsset, log: @escaping (String) -> Void) async {
        do {
            if let audible = await Self.loadMediaSelectionGroup(asset: asset, characteristic: .audible) {
                let selected = asset.preferredMediaSelection
                if let option = selected.selectedMediaOption(in: audible) {
                    log("asset preferred audible option: \(option.displayName)")
                }
            }
            if let legible = await Self.loadMediaSelectionGroup(asset: asset, characteristic: .legible) {
                log("legible options: \(legible.options.count)")
            }
        } catch {
            log("media selection load failed: \(error.localizedDescription)")
        }
    }

    private static func loadMediaSelectionGroup(
        asset: AVURLAsset,
        characteristic: AVMediaCharacteristic
    ) async -> AVMediaSelectionGroup? {
        await withCheckedContinuation { continuation in
            asset.loadMediaSelectionGroup(for: characteristic) { group, _ in
                continuation.resume(returning: group)
            }
        }
    }

    private func logAccessAndErrorLogs(_ playerItem: AVPlayerItem, log: @escaping (String) -> Void) {
        if let accessLog = playerItem.accessLog() {
            log("accessLog events: \(accessLog.events.count)")
            for (index, event) in accessLog.events.enumerated() {
                log(String(
                    format: "  accessLog[%d] uri=%@ bytes=%lld server=%@ playbackType=%@",
                    index,
                    event.uri ?? "(nil)",
                    event.numberOfBytesTransferred,
                    event.serverAddress ?? "(nil)",
                    event.playbackType ?? "(nil)"
                ))
            }
        } else {
            log("accessLog: nil")
        }

        if let errorLog = playerItem.errorLog() {
            log("errorLog events: \(errorLog.events.count)")
            for (index, event) in errorLog.events.enumerated() {
                log(String(
                    format: "  errorLog[%d] domain=%@ code=%ld uri=%@",
                    index,
                    event.errorDomain,
                    event.errorStatusCode,
                    event.uri ?? "(nil)"
                ))
            }
        } else {
            log("errorLog: nil")
        }
    }

    private func startAccessLogPolling(_ playerItem: AVPlayerItem, log: @escaping (String) -> Void) {
        accessLogTimer?.invalidate()
        var pollCount = 0
        accessLogTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                pollCount += 1
                log("accessLog poll \(pollCount):")
                self?.logAccessAndErrorLogs(playerItem, log: log)
                if pollCount >= 3 {
                    self?.accessLogTimer?.invalidate()
                    self?.accessLogTimer = nil
                }
            }
        }
    }

    private static func statusLabel(_ status: AVPlayerItem.Status) -> String {
        switch status {
        case .unknown:
            return "unknown"
        case .readyToPlay:
            return "readyToPlay"
        case .failed:
            return "failed"
        @unknown default:
            return "?\(status.rawValue)"
        }
    }

    private static func logNSErrorChain(_ error: Error, log: @escaping (String) -> Void, indent: Int = 0) {
        let ns = error as NSError
        let prefix = String(repeating: "  ", count: indent)
        log("\(prefix)NSError domain=\(ns.domain) code=\(ns.code) \(ns.localizedDescription)")
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            logNSErrorChain(underlying, log: log, indent: indent + 1)
        }
    }
}

struct AVPlayerViewControllerRepresentable: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        uiViewController.player = player
    }
}