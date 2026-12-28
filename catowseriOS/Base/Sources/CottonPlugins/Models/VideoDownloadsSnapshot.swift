//
//  VideoDownloadsSnapshot.swift
//  CottonPlugins
//

import Foundation

public struct VideoDownloadsSnapshot: Equatable, Sendable {
    public let allowedSources: [DetectedVideoSource]
    public let deniedServiceNames: [String]

    public init(allowedSources: [DetectedVideoSource], deniedServiceNames: [String]) {
        self.allowedSources = allowedSources
        self.deniedServiceNames = deniedServiceNames
    }

    public var hasAllowedSources: Bool {
        !allowedSources.isEmpty
    }

    public var hasDeniedServices: Bool {
        !deniedServiceNames.isEmpty
    }

    public var showsDownloadsAffordance: Bool {
        hasAllowedSources || hasDeniedServices
    }

    public var isDeniedOnly: Bool {
        !hasAllowedSources && hasDeniedServices
    }

    public var tableRowCount: Int {
        deniedServiceNames.count + allowedSources.count
    }
}