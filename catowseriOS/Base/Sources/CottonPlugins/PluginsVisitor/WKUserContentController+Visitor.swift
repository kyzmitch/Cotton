//
//  WKUserContentController+Visitor.swift
//  JSPlugins
//
//  Created by Andrei Ermoshin on 6/4/22.
//  Copyright © 2022 Cotton (former Catowser). All rights reserved.
//

import WebKit
import CottonBase

/// A Concrete Visitor which is in this case only one possible type from iOS SDK WebKit
extension WKUserContentController: JavaScriptPluginVisitor {
    public func canVisit(
        _ plugin: any JavaScriptPlugin,
        _ host: CottonBase.Host,
        _ canInject: Bool,
        _ injectVideoSniffer: Bool,
        _ handler: WKScriptMessageHandler
    ) -> Bool {
        guard canInject else {
            return false
        }
        if plugin is BasePlugin, !injectVideoSniffer {
            return false
        }
        guard let pluginHostName = plugin.hostKeyword else {
            return true // base plugin for every host when enabled
        }
        guard host.isSimilar(name: pluginHostName) else {
            return false
        }
        return true
    }

    public func visit(
        _ plugin: any JavaScriptPlugin,
        _ handler: WKScriptMessageHandler
    ) throws {
        let wkScript = try JSPluginFactory.shared.script(
            for: plugin,
            with: plugin.injectionTime,
            isMainFrameOnly: plugin.isMainFrameOnly
        )
        addHandler(wkScript, plugin.messageHandlerName, handler)
    }

    private func addHandler(_ script: WKUserScript, _ handlerName: String, _ handler: WKScriptMessageHandler) {
        addUserScript(script)
        removeScriptMessageHandler(forName: handlerName)
        add(handler, name: handlerName)
    }
}