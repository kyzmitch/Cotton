//
//  WebViewConfigurationCacheTests.swift
//  CottonViewModelsTests
//

import CoreBrowser
import CottonBase
import Testing
import WebKit
@testable import CottonViewModels

@MainActor
struct WebViewConfigurationCacheTests {
    @Test func configurationIdentityIsStableAcrossReads() throws {
        let viewModel = try makeViewModel()
        let first = viewModel.configuration
        let second = viewModel.configuration
        #expect(first === second)
    }

    @Test func configurationRebuildsWhenUserAgentChanges() throws {
        let viewModel = try makeViewModel()
        let first = viewModel.configuration
        viewModel.webUserAgent = .safariDesktopSites
        let second = viewModel.configuration
        #expect(first !== second)
    }

    private func makeViewModel() throws -> WebViewModelImpl {
        let domain = try DomainName(input: "www.example.com")
        let urlInfo = URLInfo(
            scheme: .https,
            path: "foo/bar",
            query: nil,
            domainName: domain,
            ipAddress: nil
        )
        let settings = Site.Settings(
            isPrivate: false,
            blockPopups: true,
            isJSEnabled: true,
            canLoadPlugins: true
        )
        let site = Site(
            urlInfo: urlInfo,
            settings: settings,
            faviconData: nil,
            searchSuggestion: nil,
            userSpecifiedTitle: nil
        )
        let context = MockedWebViewContext(
            doh: false,
            js: true,
            nativeAppRedirect: false,
            asyncApiType: .asyncAwait
        )
        return WebViewModelImpl(
            context,
            MockResolveDNSUseCase(),
            MockSelectedTabUseCase(),
            MockReplaceSelectedTabUseCase(),
            nil,
            site
        )
    }
}
