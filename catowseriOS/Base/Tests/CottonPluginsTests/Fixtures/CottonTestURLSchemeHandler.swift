import Foundation
import WebKit

/// Serves HTML fixtures and binary media for `cotton-test://` URLs in WKWebView tests.
@MainActor
final class CottonTestURLSchemeHandler: NSObject, WKURLSchemeHandler {
    private let scriptsRoot: URL

    init(scriptsRoot: URL) {
        self.scriptsRoot = scriptsRoot
    }

    func webView(_ webView: WKWebView, start urlTask: WKURLSchemeTask) {
        respond(to: urlTask)
    }

    func webView(_ webView: WKWebView, stop urlTask: WKURLSchemeTask) {}

    private func respond(to urlTask: WKURLSchemeTask) {
        do {
            guard let requestURL = urlTask.request.url else {
                throw CottonTestSchemeError.missingURL
            }
            let (data, mimeType) = try loadResource(for: requestURL)
            guard let response = HTTPURLResponse(
                url: requestURL,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: [
                    "Content-Type": mimeType,
                    "Content-Length": "\(data.count)"
                ]
            ) else {
                throw CottonTestSchemeError.missingURL
            }
            urlTask.didReceive(response)
            urlTask.didReceive(data)
            urlTask.didFinish()
        } catch {
            urlTask.didFailWithError(error)
        }
    }

    private func loadResource(for url: URL) throws -> (Data, String) {
        guard url.scheme?.lowercased() == URL.cottonTestScheme else {
            throw CottonTestSchemeError.unsupportedScheme(url.scheme ?? "")
        }

        let relativePath = try Self.relativeFixturePath(for: url)
        let fileURL = scriptsRoot.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw CottonTestSchemeError.missingFixture(relativePath)
        }

        let data = try Data(contentsOf: fileURL)
        let mimeType = Self.mimeType(for: fileURL)
        return (data, mimeType)
    }

    private static func relativeFixturePath(for url: URL) throws -> String {
        let host = url.host?.lowercased()
        let pathComponents = url.path
            .split(separator: "/")
            .map(String.init)
            .filter { !$0.isEmpty }

        let role: String
        let remainder: [String]
        if host == "pages" || host == "media" {
            guard let host else {
                throw CottonTestSchemeError.unknownHost(url.absoluteString)
            }
            role = host
            remainder = pathComponents
        } else if let first = pathComponents.first?.lowercased(), first == "pages" || first == "media" {
            role = first
            remainder = Array(pathComponents.dropFirst())
        } else if let host, !host.isEmpty, pathComponents.isEmpty {
            // WebKit sometimes collapses cotton-test://pages/foo to cotton-test://foo
            return Self.htmlPagePath(named: host)
        } else {
            throw CottonTestSchemeError.unknownHost(url.absoluteString)
        }

        switch role {
        case "pages":
            let pageName = remainder.joined(separator: "/")
            guard !pageName.isEmpty else {
                throw CottonTestSchemeError.unknownHost("pages/\(url.absoluteString)")
            }
            return Self.htmlPagePath(named: pageName)
        case "media":
            let mediaPath = remainder.joined(separator: "/")
            guard !mediaPath.isEmpty else {
                throw CottonTestSchemeError.unknownHost("media")
            }
            return "html/media/\(mediaPath)"
        default:
            throw CottonTestSchemeError.unknownHost(role)
        }
    }

    private static func htmlPagePath(named pageName: String) -> String {
        pageName.hasSuffix(".html") ? "html/\(pageName)" : "html/\(pageName).html"
    }

    private static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "html", "htm":
            return "text/html"
        case "mp4", "m4v":
            return "video/mp4"
        case "m3u8":
            return "application/vnd.apple.mpegurl"
        case "mpd":
            return "application/dash+xml"
        case "ts":
            return "video/mp2t"
        case "js":
            return "text/javascript"
        default:
            return "application/octet-stream"
        }
    }
}

extension URL {
    static let cottonTestScheme = "cotton-test"

    static func cottonTestPage(_ name: String) -> URL {
        guard let url = URL(string: "\(cottonTestScheme)://pages/\(name)") else {
            preconditionFailure("Invalid cotton-test page URL: \(name)")
        }
        return url
    }

    static func cottonTestMedia(_ path: String) -> String {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return "\(cottonTestScheme)://media/\(trimmed)"
    }
}

enum CottonTestSchemeError: LocalizedError {
    case missingURL
    case unsupportedScheme(String)
    case unknownHost(String)
    case missingFixture(String)

    var errorDescription: String? {
        switch self {
        case .missingURL:
            return "Request URL is missing"
        case .unsupportedScheme(let scheme):
            return "Unsupported URL scheme: \(scheme)"
        case .unknownHost(let host):
            return "Unknown cotton-test host: \(host)"
        case .missingFixture(let path):
            return "Fixture not found: \(path)"
        }
    }
}