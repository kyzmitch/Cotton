//
//  ReplaceSelectedTabUseCase.swift
//  CoreBrowser
//
//  Created by Andrey Ermoshin on 04.01.2024.
//  Copyright © 2024 Cotton (former Catowser). All rights reserved.
//

import AutoMockable
import Foundation
import CoreBrowser
import CottonTabs
import BaseUseCaseKit

/// Replace selected tab use case.
public protocol ReplaceSelectedTabUseCase: CoreUseCase, AutoMockable, Sendable {
    /// Replaces currently active tab by combining two operations
    ///
    /// - Parameter tabContent: A tab content to replace with
    func execute(input: CoreBrowser.Tab.ContentType) async throws
    /// A page-load callback may only update the site tab that initiated it.
    func execute(input: CoreBrowser.Tab.ContentType, expectedSiteTabID: UUID) async throws
}

public final class ReplaceSelectedTabUseCaseImpl: ReplaceSelectedTabUseCase {
    private let tabsDataService: any TabsDataServiceProtocol

    public init(_ tabsDataService: any TabsDataServiceProtocol) {
        self.tabsDataService = tabsDataService
    }

    public func execute(input tabContent: CoreBrowser.Tab.ContentType) async throws {
        try await replace(tabContent, expectedSiteTabID: nil)
    }

    public func execute(input: CoreBrowser.Tab.ContentType, expectedSiteTabID: UUID) async throws {
        try await replace(input, expectedSiteTabID: expectedSiteTabID)
    }

    private func replace(_ tabContent: CoreBrowser.Tab.ContentType, expectedSiteTabID: UUID?) async throws {
        let serviceData = await tabsDataService.sendCommand(
            .replaceContent(tabContent, expectedSiteTabID: expectedSiteTabID),
            nil
        )
        guard case let .finished(result) = serviceData.tabContentReplaced else {
            throw AppError.commandNotFinishedYet
        }
        switch result {
        case .failure(let error):
            throw AppError.tabsServiceError(error)
        case .success:
            return
        }
    }
}
