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
    case videoSources([DetectedVideoSource])

    var itemsCount: Int {
        switch self {
        case .instagram(let nodes):
            return nodes.count
        case .videoSources(let sources):
            return sources.count
        }
    }
}

extension TagsSiteDataSource: Equatable {}