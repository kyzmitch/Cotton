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
        Task { @MainActor in
            do {
                let (data, mimeType) = try loadResource(for: urlTask.request.url)
                urlTask.didReceive(
                    URLResponse(
                        url: urlTask.request.url,
                        mimeType: mimeType,
                        expectedContentLength: data.count,
                        textEncodingName: mimeType.hasPrefix("text/") ? "utf-8" : nil
                    )
                )
                urlTask.didReceive(data)
                urlTask.didFinish()
            } catch {
                urlTask.didFailWithError(error)
            }
        }
    }

    func webView(_ webView: WKWebView, stop urlTask: WKURLSchemeTask) {}

    private func loadResource(for url: URL?) throws -> (Data, String) {
        guard let url else {
            throw CottonTestSchemeError.missingURL
        }
        guard url.scheme == CottonTestURL.scheme else {
            throw CottonTestSchemeError.unsupportedScheme(url.scheme ?? "")
        }

        let relativePath: String
        switch url.host?.lowercased() {
        case "pages":
            let pageName = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            relativePath = "html/\(pageName.hasSuffix(".html") ? pageName : "\(pageName).html")"
        case "media":
            relativePath = "html/media\(url.path)"
        default:
            throw CottonTestSchemeError.unknownHost(url.host ?? "")
        }

        let fileURL = scriptsRoot.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw CottonTestSchemeError.missingFixture(relativePath)
        }

        let data = try Data(contentsOf: fileURL)
        let mimeType = Self.mimeType(for: fileURL)
        return (data, mimeType)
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

enum CottonTestURL {
    static let scheme = "cotton-test"

    static func page(_ name: String) -> URL {
        URL(string: "\(scheme)://pages/\(name)")!
    }

    static func media(_ path: String) -> String {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return "\(scheme)://media/\(trimmed)"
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