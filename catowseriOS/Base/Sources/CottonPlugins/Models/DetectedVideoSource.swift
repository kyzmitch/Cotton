//
//  DetectedVideoSource.swift
//  CottonPlugins
//

import Foundation

public struct DetectedVideoSource: Sendable, Equatable {
    public enum Kind: String, Sendable, Codable, Equatable {
        case progressive
        case hls
        case dash
        case blob
    }

    public let url: URL
    public let kind: Kind
    public let mimeType: String?
    public let posterURL: URL?
    public let title: String?
    public let pageURL: URL?
    public let via: [String]
    public let isProtected: Bool
    public let durationSeconds: Double?

    public init(
        url: URL,
        kind: Kind,
        mimeType: String? = nil,
        posterURL: URL? = nil,
        title: String? = nil,
        pageURL: URL? = nil,
        via: [String],
        isProtected: Bool = false,
        durationSeconds: Double? = nil
    ) {
        self.url = url
        self.kind = kind
        self.mimeType = mimeType
        self.posterURL = posterURL
        self.title = title
        self.pageURL = pageURL
        self.via = via
        self.isProtected = isProtected
        self.durationSeconds = durationSeconds
    }
}

extension DetectedVideoSource {
    public var fileDescription: String {
        title ?? pageURL?.host ?? url.host ?? "video"
    }
}

extension DetectedVideoSource {
    /// Returns `nil` when the wire object fails validation (scheme, length, required fields).
    init?(wireDictionary: [String: Any], pageTitle: String?, pageURL: URL?) {
        guard let urlString = wireDictionary["url"] as? String,
              urlString.count <= DetectedSourcesStore.maxURLLength,
              let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased() else {
            return nil
        }

        guard let kindRaw = wireDictionary["kind"] as? String,
              let reportedKind = Kind(rawValue: kindRaw) else {
            return nil
        }

        let allowedSchemes: Set<String> = ["http", "https", "blob"]
        guard allowedSchemes.contains(scheme) else {
            return nil
        }

        guard let kind = Self.resolvedKind(reportedKind, scheme: scheme) else {
            return nil
        }

        let viaRaw = wireDictionary["via"] as? String ?? ""
        let via = viaRaw
            .split(separator: "+", omittingEmptySubsequences: true)
            .map(String.init)
        guard !via.isEmpty else {
            return nil
        }

        let mimeValue = wireDictionary["mime"]
        let mimeType = (mimeValue is NSNull) ? nil : mimeValue as? String

        let posterURL = Self.optionalHTTPURL(wireDictionary["poster"] as? String)
        let isProtected = wireDictionary["protected"] as? Bool ?? false
        let durationSeconds = wireDictionary["duration"] as? Double

        self.init(
            url: url,
            kind: kind,
            mimeType: mimeType,
            posterURL: posterURL,
            title: pageTitle,
            pageURL: pageURL,
            via: via,
            isProtected: isProtected,
            durationSeconds: durationSeconds
        )
    }

    /// blob: URLs are retained only as non-downloadable markers, even if the
    /// page labels them as a downloadable kind.
    private static func resolvedKind(_ reportedKind: Kind, scheme: String) -> Kind? {
        if scheme == "blob" || reportedKind == .blob {
            return .blob
        }
        return ["http", "https"].contains(scheme) ? reportedKind : nil
    }

    private static func optionalHTTPURL(_ raw: String?) -> URL? {
        guard let raw, !raw.isEmpty, raw.count <= DetectedSourcesStore.maxURLLength else {
            return nil
        }
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        return ["http", "https"].contains(scheme) ? url : nil
    }
}
