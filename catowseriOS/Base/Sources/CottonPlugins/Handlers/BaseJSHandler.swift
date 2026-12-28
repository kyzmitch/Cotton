//
//  BaseJSHandler.swift
//  JSPlugins
//
//  Created by Andrei Ermoshin on 30/04/2019.
//  Copyright © 2019 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import WebKit
import CottonLogs

/// Handler for the base java script based web site,
///
/// should be main actor because it confirms to `WKScriptMessageHandler`.
/// Also, it should subclass from NSObject because confirmation to `WKScriptMessageHandler`
/// is based on `NSObjectProtocol`.
@MainActor final class BaseJSHandler: NSObject {
    private weak var delegate: BasePluginContentDelegate?

    init(_ delegate: BasePluginContentDelegate) {
        self.delegate = delegate
        super.init()
    }

    private override init() {
        super.init()
    }
}

fileprivate extension BaseJSHandler {
    enum MessageKey: String {
        case log = "log"
        case html = "html"
        case mediaSources = "mediaSources"
        case domVideos = "domVideos"
    }
}

extension BaseJSHandler: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let args = message.body as? [String: Any] else {
            CottonLogger.plugins.warning("\(#function) message.body has unexpected format")
            return
        }

        guard let webView = message.webView else {
            CottonLogger.plugins.warning("\(#function) message.webView is nil")
            return
        }

        for (key, value) in args {
            #if DEBUG
            Self.appendVerifyLog("handler key=\(key)")
            #endif
            switch MessageKey(rawValue: key) {
            case .log? where value is String:
                // swiftlint:disable:next force_cast
                CottonLogger.plugins.info("JS Base log: \(value as! String)")
            case .html?:
                handleHtmlKey(value, webView: webView, frameInfo: message.frameInfo)
            case .mediaSources?:
                handleMediaSourcesKey(value, webView: webView, frameInfo: message.frameInfo)
            case .domVideos?:
                CottonLogger.plugins.warning("received retired domVideos key; ignoring")
            default:
                CottonLogger.plugins.warning("unexpected key \(key)")
            }
        }
    }
}

private extension BaseJSHandler {
    func payloadByteCount(_ value: Any) -> Int? {
        guard let string = value as? String else {
            return nil
        }
        return string.utf8.count
    }

    func handleMediaSourcesKey(_ value: Any, webView: WKWebView, frameInfo: WKFrameInfo) {
        guard let byteCount = payloadByteCount(value) else {
            CottonLogger.plugins.warning("mediaSources value is not a string")
            return
        }
        guard byteCount <= DetectedSourcesStore.mediaSourcesPayloadMaxBytes else {
            CottonLogger.plugins.warning("mediaSources payload exceeds size limit (\(byteCount) bytes)")
            return
        }
        guard let jsonData = Data.dataFrom(value) else {
            return
        }

        let decoded: Data.MediaSourcesMessageV1
        do {
            decoded = try jsonData.decodeMediaSourcesMessageV1()
        } catch Data.MediaSourcesDecodingError.unsupportedVersion(let version) {
            CottonLogger.plugins.warning("unsupported mediaSources version \(version)")
            return
        } catch Data.MediaSourcesDecodingError.tooManySources(let count) {
            CottonLogger.plugins.warning("mediaSources batch exceeds per-message limit (\(count))")
            return
        } catch {
            CottonLogger.plugins.error("failed to decode mediaSources: \(error)")
            return
        }

        guard !decoded.sources.isEmpty else {
            return
        }

        delegate?.didReceiveVideoSources(decoded.sources, in: webView, frameInfo: frameInfo)
    }

    func handleHtmlKey(_ value: Any, webView: WKWebView, frameInfo: WKFrameInfo) {
        guard let byteCount = payloadByteCount(value) else {
            return
        }
        guard byteCount <= DetectedSourcesStore.htmlPayloadMaxBytes else {
            CottonLogger.plugins.warning("html payload exceeds size limit (\(byteCount) bytes)")
            return
        }
        guard let jsonObject = Data.dataFrom(value) else {
            return
        }

        let htmlContentMsg: HTMLContentMessage
        do {
            htmlContentMsg = try JSONDecoder().decode(HTMLContentMessage.self, from: jsonObject)
        } catch HTMLContentMessageError.unsupportedVersion(let version) {
            CottonLogger.plugins.warning("unsupported html message version \(version)")
            return
        } catch {
            CottonLogger.plugins.error("HTML content is corrupted: \(error)")
            return
        }

        let sources = htmlContentMsg.detectedVideoSourcesFromMarkup()
        guard !sources.isEmpty else {
            return
        }

        delegate?.didReceiveVideoSources(sources, in: webView, frameInfo: frameInfo)
    }
}

#if DEBUG
private extension BaseJSHandler {
    static func appendVerifyLog(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let text = "\(stamp) \(line)\n"
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("cotton-verify.log")
        guard let data = text.data(using: .utf8) else {
            return
        }
        if FileManager.default.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        } else {
            try? data.write(to: url)
        }
    }
}
#endif