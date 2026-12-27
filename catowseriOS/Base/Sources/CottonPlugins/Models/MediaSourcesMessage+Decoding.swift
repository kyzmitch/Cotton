//
//  MediaSourcesMessage+Decoding.swift
//  CottonPlugins
//

import Foundation
import CottonLogs

extension Data {
    struct MediaSourcesMessageV1: Equatable {
        let sources: [DetectedVideoSource]
    }

    enum MediaSourcesDecodingError: Error, Equatable {
        case invalidJSON
        case unsupportedVersion(Int)
        case tooManySources(Int)
    }

    func decodeMediaSourcesMessageV1() throws -> MediaSourcesMessageV1 {
        guard let root = try JSONSerialization.jsonObject(with: self) as? [String: Any] else {
            throw MediaSourcesDecodingError.invalidJSON
        }

        let version = root["v"] as? Int ?? -1
        guard version == 1 else {
            throw MediaSourcesDecodingError.unsupportedVersion(version)
        }

        let page = root["page"] as? [String: Any] ?? [:]
        let pageTitle = page["title"] as? String
        let pageURLString = page["url"] as? String
        let pageURL = pageURLString.flatMap { URL(string: $0) }

        guard let rawSources = root["sources"] as? [[String: Any]] else {
            return MediaSourcesMessageV1(sources: [])
        }

        if rawSources.count > DetectedSourcesStore.maxSourcesPerMessage {
            throw MediaSourcesDecodingError.tooManySources(rawSources.count)
        }

        var sources: [DetectedVideoSource] = []
        for (index, wire) in rawSources.enumerated() {
            if let source = DetectedVideoSource(wireDictionary: wire, pageTitle: pageTitle, pageURL: pageURL) {
                sources.append(source)
            } else {
                CottonLogger.plugins.warning("skipped invalid mediaSources entry at index \(index)")
            }
        }

        return MediaSourcesMessageV1(sources: sources)
    }
}