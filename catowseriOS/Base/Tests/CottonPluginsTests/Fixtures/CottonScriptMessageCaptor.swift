import Foundation
import WebKit

struct CapturedScriptMessage {
    let name: String
    let payload: [String: Any]

    var mediaSourcesEnvelope: [String: Any]? {
        guard let jsonString = payload["mediaSources"] as? String,
              let data = jsonString.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    var htmlPayload: [String: Any]? {
        guard let jsonString = payload["html"] as? String,
              let data = jsonString.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    func sourceURLs() -> [String] {
        guard let sources = mediaSourcesEnvelope?["sources"] as? [[String: Any]] else {
            return []
        }
        return sources.compactMap { $0["url"] as? String }
    }
}

@MainActor
final class CottonScriptMessageCaptor: NSObject, WKScriptMessageHandler {
    private(set) var messages: [CapturedScriptMessage] = []

    func reset() {
        messages = []
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let payload = message.body as? [String: Any] else {
            return
        }
        messages.append(CapturedScriptMessage(name: message.name, payload: payload))
    }

    func messages(withKey key: String) -> [CapturedScriptMessage] {
        messages.filter { $0.payload[key] != nil }
    }

    func allReportedSourceURLs() -> [String] {
        messages.flatMap { $0.sourceURLs() }
    }
}