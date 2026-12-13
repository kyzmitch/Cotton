import Foundation
import WebKit

struct CapturedScriptMessage: Sendable, Equatable {
    let name: String
    let bodyDescription: String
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
        let bodyDescription: String
        if let string = message.body as? String {
            bodyDescription = string
        } else if let dict = message.body as? [String: Any] {
            bodyDescription = String(describing: dict)
        } else if let array = message.body as? [Any] {
            bodyDescription = String(describing: array)
        } else {
            bodyDescription = String(describing: message.body)
        }
        messages.append(
            CapturedScriptMessage(name: message.name, bodyDescription: bodyDescription)
        )
    }

    func messages(containing key: String) -> [CapturedScriptMessage] {
        messages.filter { $0.bodyDescription.contains(key) }
    }
}