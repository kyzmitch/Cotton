//
//  Element+DetectedVideoSource.swift
//  CottonPlugins
//

import Foundation
import SwiftSoup

private let playableSourceTypes: Set<String> = [
    "video/mp4",
    "video/quicktime",
    "video/x-m4v",
    "application/vnd.apple.mpegurl",
    "application/x-mpegurl",
    "audio/mpeg",
    "audio/mp4",
    "audio/aac"
]

extension Element {
    /// Produces at most one markup-channel source per `video` or `audio` element.
    public func detectedVideoSource(pageTitle: String?, pageURL: URL?) -> DetectedVideoSource? {
        let tag = tagName().lowercased()
        guard tag == "video" || tag == "audio" else {
            return nil
        }

        let absoluteURL: String
        if (try? hasAttr("src")) == true,
           let rawSrc = try? attr("src"),
           !rawSrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let resolved = try? absUrl("src"),
           !resolved.isEmpty {
            absoluteURL = resolved
        } else if let childURL = preferredSourceChildAbsoluteURL() {
            absoluteURL = childURL
        } else {
            return nil
        }

        guard absoluteURL.count <= DetectedSourcesStore.maxURLLength,
              let url = URL(string: absoluteURL),
              let scheme = url.scheme?.lowercased() else {
            return nil
        }

        let kind: DetectedVideoSource.Kind
        switch scheme {
        case "blob":
            kind = .blob
        case "http", "https":
            kind = Self.kind(forHTTPURL: url)
        default:
            return nil
        }

        return DetectedVideoSource(
            url: url,
            kind: kind,
            mimeType: nil,
            posterURL: posterHTTPURL(),
            title: pageTitle,
            pageURL: pageURL,
            via: ["markup"],
            isProtected: false
        )
    }

    private static func kind(forHTTPURL url: URL) -> DetectedVideoSource.Kind {
        switch url.pathExtension.lowercased() {
        case "m3u8":
            return .hls
        case "mpd":
            return .dash
        default:
            return .progressive
        }
    }

    private func preferredSourceChildAbsoluteURL() -> String? {
        guard let sources = try? select("source") else {
            return nil
        }
        var fallback: String?
        for source in sources.array() {
            guard (try? source.hasAttr("src")) == true,
                  let rawSrc = try? source.attr("src"),
                  !rawSrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let resolved = try? source.absUrl("src"),
                  !resolved.isEmpty else {
                continue
            }
            let type = (try? source.attr("type"))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() ?? ""
            if type.isEmpty || playableSourceTypes.contains(type) {
                return resolved
            }
            if fallback == nil {
                fallback = resolved
            }
        }
        return fallback
    }

    private func posterHTTPURL() -> URL? {
        guard (try? hasAttr("poster")) == true,
              let rawPoster = try? attr("poster"),
              !rawPoster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let absolute = try? absUrl("poster"),
              !absolute.isEmpty,
              absolute.count <= DetectedSourcesStore.maxURLLength,
              let url = URL(string: absolute),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme) else {
            return nil
        }
        return url
    }
}
