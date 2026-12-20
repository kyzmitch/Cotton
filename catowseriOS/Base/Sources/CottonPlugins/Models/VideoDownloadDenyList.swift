//
//  VideoDownloadDenyList.swift
//  CottonPlugins
//

import Foundation

extension String {
    private struct DenyListEntry {
        let host: String
        let displayName: String
    }

    private static let videoDownloadDenyListEntries: [DenyListEntry] = [
        DenyListEntry(host: "youtube.com", displayName: "YouTube"),
        DenyListEntry(host: "youtu.be", displayName: "YouTube"),
        DenyListEntry(host: "youtube-nocookie.com", displayName: "YouTube"),
        DenyListEntry(host: "googlevideo.com", displayName: "YouTube"),
        DenyListEntry(host: "music.apple.com", displayName: "Apple Music")
    ]

    /// Returns a deny-list display name when this host matches a blocked service.
    public func deniedVideoDownloadServiceName() -> String? {
        let normalized = lowercased()
        for entry in Self.videoDownloadDenyListEntries where normalized.matchesDeniedVideoDownloadHost(entry.host) {
            return entry.displayName
        }
        return nil
    }

    func matchesDeniedVideoDownloadHost(_ deniedHost: String) -> Bool {
        self == deniedHost || hasSuffix("." + deniedHost)
    }
}

extension URL {
    /// Returns a deny-list display name when any of the hosts matches.
    public static func deniedVideoDownloadServiceName(
        pageURL: URL?,
        frameURL: URL?,
        sourceURL: URL
    ) -> String? {
        let hosts = [pageURL?.host, frameURL?.host, sourceURL.host].compactMap { $0 }
        for host in hosts {
            if let displayName = host.deniedVideoDownloadServiceName() {
                return displayName
            }
        }
        return nil
    }
}
