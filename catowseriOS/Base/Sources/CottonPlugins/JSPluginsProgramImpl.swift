//
//  JSPluginsProgramImpl.swift
//  JSPlugins
//
//  Created by Andrei Ermoshin on 18/03/2019.
//  Copyright © 2019 Cotton (former Catowser). All rights reserved.
//

import Foundation
import WebKit
import CottonBase
import CottonLogs

/// Host type is a model and can be sendable.
/// Can mark it as retroactive because it is from my CottonBase library.
extension CottonBase.Host: @unchecked @retroactive Sendable {}

/**
 An Object Structure (Program) from visitor desgin pattern. Could be a Composite.
 Should be main actor because it stores wk handlers which are marked as
 main actors in the sdk.
 */
@MainActor
public final class JSPluginsProgramImpl: JSPluginsProgram, @preconcurrency Equatable {
    public let plugins: [HandlablePlugin]

    public init(
        _ plugins: [HandlablePlugin]
    ) {
        guard !plugins.isEmpty else {
            fatalError("Plugins program was initialized with 0 JS plugins")
        }
        self.plugins = plugins
    }

    public func inject(
        to visitor: WKUserContentController,
        context: CottonBase.Host,
        canInject: Bool,
        injectVideoSniffer: Bool
    ) {
        guard !plugins.isEmpty else {
            return
        }
        guard canInject else {
            visitor.removeAllUserScripts()
            #if DEBUG
            Self.appendVerifyLog("inject skipped canInject=false")
            #endif
            return
        }
        visitor.removeAllUserScripts() // reset old state
        plugins.forEach { pair in
            do {
                try pair.plugin.accept(visitor, context, canInject, injectVideoSniffer, pair.handler)
                #if DEBUG
                Self.appendVerifyLog("inject ok plugin=\(pair.plugin.jsFileName) sniffer=\(injectVideoSniffer)")
                #endif
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                CottonLogger.plugins.error("\(#function) failed to load plugin: \(message)")
                #if DEBUG
                Self.appendVerifyLog("inject fail plugin=\(pair.plugin.jsFileName) \(message)")
                #endif
            }
        }
    }

    public func enable(
        on webView: JavaScriptEvaluateble,
        context: CottonBase.Host,
        jsEnabled: Bool
    ) {
        guard !plugins.isEmpty else {
            return
        }
        plugins
            .filter { pair in
                guard let pluginHostName = pair.plugin.hostKeyword else {
                    return true
                }
                guard context.isSimilar(name: pluginHostName) else {
                    return false
                }
                return true
            }
            .compactMap { $0.plugin.scriptString(jsEnabled) }
            .forEach { webView.evaluate(jsScript: $0)}
    }
}

extension JSPluginsProgramImpl {
    public static func == (lhs: JSPluginsProgramImpl, rhs: JSPluginsProgramImpl) -> Bool {
        guard lhs.plugins.count == rhs.plugins.count else {
            return false
        }
        var index = 0
        while index < lhs.plugins.count {
            let lPair = lhs.plugins[index]
            let rPair = rhs.plugins[index]
            #warning("TODO: rework or remove, cause this code is hard to scale")
            if let lInst = lPair.plugin as? InstagramContentPlugin, let rInst = rPair.plugin as? InstagramContentPlugin, lInst == rInst {
                index += 1
                continue
            } else if let lInst = lPair.plugin as? BasePlugin, let rInst = rPair.plugin as? BasePlugin, lInst == rInst {
                index += 1
                continue
            } else {
                return false
            }
        }
        return true
    }
}

#if DEBUG
private extension JSPluginsProgramImpl {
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
