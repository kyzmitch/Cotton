//
//  DetectedSourcesStore.swift
//  CottonPlugins
//

import Foundation
import CottonLogs
import WebKit

/// Aggregates detected sources for one `WKWebView`, merging by URL.
public final class DetectedSourcesStore {
    private var entries: [String: DetectedVideoSource] = [:]
    private var deniedServiceNames: Set<String> = []

    public init() {}

    public var sources: [DetectedVideoSource] {
        entries.values.sorted { $0.url.absoluteString < $1.url.absoluteString }
    }

    public var isEmpty: Bool {
        entries.isEmpty && deniedServiceNames.isEmpty
    }

    public func snapshot() -> VideoDownloadsSnapshot {
        VideoDownloadsSnapshot(
            allowedSources: sources,
            deniedServiceNames: deniedServiceNames.sorted()
        )
    }

    @discardableResult
    public func ingest(_ incoming: [DetectedVideoSource], frameURL: URL?) -> VideoDownloadsSnapshot {
        var allowedBatch: [DetectedVideoSource] = []
        for source in incoming {
            if let deniedName = URL.deniedVideoDownloadServiceName(
                pageURL: source.pageURL,
                frameURL: frameURL,
                sourceURL: source.url
            ) {
                deniedServiceNames.insert(deniedName)
            } else {
                allowedBatch.append(source)
            }
        }
        merge(allowedBatch)
        return snapshot()
    }

    @discardableResult
    public func merge(_ incoming: [DetectedVideoSource]) -> [DetectedVideoSource] {
        for source in incoming {
            let key = source.url.absoluteString
            if var existing = entries[key] {
                existing = existing.merged(with: source)
                entries[key] = existing
            } else if entries.count >= DetectedSourcesStore.maxSourcesPerDocument {
                CottonLogger.plugins.warning("per-web-view source cap reached; dropping \(key)")
            } else {
                entries[key] = source
            }
        }
        return sources
    }

    public func reset() {
        entries.removeAll()
        deniedServiceNames.removeAll()
    }
}

extension DetectedVideoSource {
    func merged(with other: DetectedVideoSource) -> DetectedVideoSource {
        let mergedVia = Array(Set(via + other.via)).sorted()
        return DetectedVideoSource(
            url: url,
            kind: kind,
            mimeType: other.mimeType ?? mimeType,
            posterURL: other.posterURL ?? posterURL,
            title: other.title ?? title,
            pageURL: other.pageURL ?? pageURL,
            via: mergedVia,
            isProtected: isProtected || other.isProtected,
            durationSeconds: other.durationSeconds ?? durationSeconds
        )
    }
}

extension DetectedSourcesStore {
    static let mediaSourcesPayloadMaxBytes = 256 * 1024
    static let htmlPayloadMaxBytes = 1_024 * 1024
    static let maxSourcesPerMessage = 50
    static let maxSourcesPerDocument = 200
    static let maxURLLength = 2048
}

/// Associates `DetectedSourcesStore` instances with live `WKWebView` objects.
public final class DetectedSourcesRegistry: @unchecked Sendable {
    public static let shared = DetectedSourcesRegistry()

    private var stores: [ObjectIdentifier: DetectedSourcesStore] = [:]
    private let lock = NSLock()

    private init() {}

    public func store(for webView: WKWebView) -> DetectedSourcesStore {
        let key = ObjectIdentifier(webView)
        lock.lock()
        defer { lock.unlock() }
        if let existing = stores[key] {
            return existing
        }
        let created = DetectedSourcesStore()
        stores[key] = created
        return created
    }

    public func snapshot(for webView: WKWebView) -> VideoDownloadsSnapshot {
        store(for: webView).snapshot()
    }

    @discardableResult
    public func ingest(
        _ incoming: [DetectedVideoSource],
        into webView: WKWebView,
        frameURL: URL?
    ) -> VideoDownloadsSnapshot {
        store(for: webView).ingest(incoming, frameURL: frameURL)
    }

    public func reset(for webView: WKWebView) {
        store(for: webView).reset()
    }
}