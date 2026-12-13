//
//  VideoDownloadDenyList.swift
//  CottonPlugins
//

import Foundation

public enum VideoDownloadDenyList {
    private struct Entry {
        let host: String
        let displayName: String
    }

    private static let entries: [Entry] = [
        Entry(host: "youtube.com", displayName: "YouTube"),
        Entry(host: "youtu.be", displayName: "YouTube"),
        Entry(host: "youtube-nocookie.com", displayName: "YouTube"),
        Entry(host: "googlevideo.com", displayName: "YouTube"),
        Entry(host: "music.apple.com", displayName: "Apple Music")
    ]

    /// Returns a deny-list display name when any of the hosts matches.
    public static func deniedServiceName(
        pageURL: URL?,
        frameURL: URL?,
        sourceURL: URL
    ) -> String? {
        let hosts = [pageURL?.host, frameURL?.host, sourceURL.host].compactMap { $0 }
        for host in hosts {
            if let displayName = deniedDisplayName(forHost: host) {
                return displayName
            }
        }
        return nil
    }

    public static func deniedDisplayName(forHost host: String) -> String? {
        let normalized = host.lowercased()
        for entry in entries where hostMatches(normalized, deniedHost: entry.host) {
            return entry.displayName
        }
        return nil
    }

    static func hostMatches(_ host: String, deniedHost: String) -> Bool {
        host == deniedHost || host.hasSuffix("." + deniedHost)
    }
}