//
//  WebView.swift
//  catowser
//
//  Created by Andrei Ermoshin on 12/19/22.
//  Copyright © 2022 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import SwiftUI
import CottonBase
import CottonViewModels
import ViewsBase
import CottonLogs

/// A special case web view interface only for SwiftUI
/// because we have to reuse existing web view for all the tabs
@MainActor
protocol WebViewReusable: AnyObject {
    func resetTo(_ site: Site, tabID: UUID)
}

/// web view specific to SwiftUI
struct WebView<W: WebViewModel>: View {
    @ObservedObject private var viewModel: W
    /// Initial site with an url to load the web view
    private let site: Site
    /// A workaround to avoid unnecessary web view updates
    private let webViewNeedsUpdate: Bool
    /// Selected swiftUI mode which is set at app start
    private let mode: SwiftUIMode

    init(
        _ viewModel: W,
        _ site: Site,
        _ webViewNeedsUpdate: Bool,
        _ mode: SwiftUIMode
    ) {
        self.viewModel = viewModel
        self.site = site
        self.webViewNeedsUpdate = webViewNeedsUpdate
        self.mode = mode
    }

    var body: some View {
        /// There is no system WebView type for SwiftUI,  so that, the mode is not used for now
        WebViewLegacyView(viewModel, site, webViewNeedsUpdate)
    }
}

/// SwiftUI wrapper around UIKit web view view controller
private struct WebViewLegacyView: CatowserUIVCRepresentable {
    typealias UIViewControllerType = UIViewController

    @EnvironmentObject private var browserContentVM: BrowserContentViewModel

    private let viewModel: any WebViewModel
    /// Initial site with an url to load the web view
    private let site: Site
    /// A workaround to avoid unnecessary web view updates
    private let webViewNeedsUpdate: Bool
    /// Usual coordinator can't really be used for SwiftUI navigation
    /// but for the legacy view it has to be passed
    private let dummyArgument: WebContentCoordinator? = nil

    init(
        _ viewModel: any WebViewModel,
        _ site: Site,
        _ webViewNeedsUpdate: Bool
    ) {
        self.viewModel = viewModel
        self.site = site
        self.webViewNeedsUpdate = webViewNeedsUpdate
    }

    /**
     - Can't save web view interface here because
     `View` & `UIViewControllerRepresentable` is immutable type,
     or actually this function `makeUIViewController` is not mutable.

     - Could be possible to fetch it from `WebViewsReuseManager` if it is
     configured to use web views cache.

     - `makeUIViewController` is not called more than once
     which is not expected, but at least `updateUIViewController`
     is getting called when the state changes. So, that a web view controller
     can't be replaced with a new one on SwiftUI level
     and most likely advantage of `WebViewsReuseManager` can't be used here.
     We have to re-create web view inside view controller.
     */
    func makeUIViewController(context: Context) -> UIViewControllerType {
        viewModel.siteNavigation?.showLoadingProgress(false)
        viewModel.representedTabID = browserContentVM.selectedTabID
        let manager = UIServiceRegistry.shared().reuseManager
        let vc = try? manager.controllerFor(site, dummyArgument, viewModel, .swiftUIWrapper)
        // Bypasses `WebViewReusable.resetTo` isResetable guard for first embed.
        // View recreates/loads when it observes `.updatingWebView` on `statePublisher`.
        viewModel.sendAction(.openSite(site)) { result in
            if case .failure(let error) = result {
                CottonLogger.webView.error(error.localizedDescription)
            }
        }
        // swiftlint:disable:next force_unwrapping
        return vc!.viewController
    }

    func updateUIViewController(
        _ uiViewController: UIViewControllerType,
        context: Context
    ) {
        guard let reusableWebView = uiViewController as? WebViewReusable else {
            return
        }
        // View update is getting called sometimes when it is not expected
        // so, that, using a boolean state variable to avoid unnecessary updates
        guard webViewNeedsUpdate, let tabID = browserContentVM.selectedTabID else {
            return
        }
        reusableWebView.resetTo(site, tabID: tabID)
    }
}
