//
//  HTMLContentMessage.swift
//  JSPlugins
//

import Foundation
import SwiftSoup
import CottonLogs

struct HTMLContentMessage: Decodable {
    let version: Int
    let pageURL: URL?
    let baseURI: String
    let title: String?
    let document: Document

    enum CodingKeys: String, CodingKey {
        case version = "v"
        case pageURL
        case baseURI
        case title
        case htmlString
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        guard version == 1 else {
            throw HTMLContentMessageError.unsupportedVersion(version)
        }
        if let pageURLString = try container.decodeIfPresent(String.self, forKey: .pageURL) {
            pageURL = URL(string: pageURLString)
        } else {
            pageURL = nil
        }
        baseURI = try container.decode(String.self, forKey: .baseURI)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        let htmlString = try container.decode(String.self, forKey: .htmlString)
        document = try SwiftSoup.parse(htmlString, baseURI)
    }

    func detectedVideoSourcesFromMarkup() -> [DetectedVideoSource] {
        let elements: Elements
        do {
            elements = try document.select("video, audio")
        } catch {
            CottonLogger.plugins.error("markup channel failed to select media elements: \(error)")
            return []
        }

        return elements.array().compactMap { element in
            element.detectedVideoSource(pageTitle: title, pageURL: pageURL)
        }
    }
}

enum HTMLContentMessageError: Error, Equatable {
    case unsupportedVersion(Int)
}