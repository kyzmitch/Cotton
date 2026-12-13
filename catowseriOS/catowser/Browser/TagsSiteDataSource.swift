//
//  TagsSiteDataSource.swift
//  catowser
//
//  Created by Andrei Ermoshin on 4/22/19.
//  Copyright © 2019 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import Foundation
import CottonPlugins

enum TagsSiteDataSource {
    case instagram([InstagramVideoNode])
    case videoDownloads(VideoDownloadsSnapshot)

    var itemsCount: Int {
        switch self {
        case .instagram(let nodes):
            return nodes.count
        case .videoDownloads(let snapshot):
            return snapshot.tableRowCount
        }
    }

    var videoDownloadsSnapshot: VideoDownloadsSnapshot? {
        if case .videoDownloads(let snapshot) = self {
            return snapshot
        }
        return nil
    }
}

extension TagsSiteDataSource: Equatable {}