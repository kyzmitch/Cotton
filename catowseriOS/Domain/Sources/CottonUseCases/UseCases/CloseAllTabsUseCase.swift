//
//  CloseAllTabsUseCase.swift
//  CoreBrowser
//
//  Created by Andrey Ermoshin on 04.01.2024.
//  Copyright © 2024 Cotton (former Catowser). All rights reserved.
//

import AutoMockable
import BaseUseCaseKit
import CoreBrowser
import CottonTabs

// MARK: - Interface

/// Close all tabs use case.
/// Leaves exactly one tab with the default content, and that tab is selected.
public protocol CloseAllTabsUseCase: CoreUseCase, AutoMockable, Sendable
where Input == Void, Output == Void { }

// MARK: - Implementation

public final class CloseAllTabsUseCaseImpl: CloseAllTabsUseCase {
    private let tabsDataService: any TabsDataServiceProtocol
    private let addTabUseCase: any AddTabUseCase
    private let selectTabUseCase: any SelectTabUseCase
    private let positioning: TabsStatesInterface

    public init(
        _ tabsDataService: any TabsDataServiceProtocol,
        _ addTabUseCase: any AddTabUseCase,
        _ selectTabUseCase: any SelectTabUseCase,
        _ positioning: TabsStatesInterface
    ) {
        self.tabsDataService = tabsDataService
        self.addTabUseCase = addTabUseCase
        self.selectTabUseCase = selectTabUseCase
        self.positioning = positioning
    }

    public func execute(input: Void) async throws {
        let serviceData = await tabsDataService.sendCommand(.closeAll, nil)
        guard case let .finished(result) = serviceData.allTabsClosed else {
            throw AppError.commandNotFinishedYet
        }
        if case .failure(let error) = result {
            throw AppError.tabsServiceError(error)
        }
        let contentState = await positioning.contentState
        let newTab = CoreBrowser.Tab(contentType: contentState)
        try await addTabUseCase.execute(input: newTab)
        // The add strategy may not activate new tabs, but the only remaining tab must be selected.
        try await selectTabUseCase.execute(input: newTab)
    }
}
