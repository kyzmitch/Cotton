//
//  ReplaceSelectedTabUseCaseTests.swift
//  CottonUseCasesTests
//

import CoreBrowser
import CottonTabs
import CottonUseCases
import Foundation
import Testing

struct ReplaceSelectedTabUseCaseTests {
    @Test func replaceWithDifferentContentClearsPreview() async throws {
        let other = CoreBrowser.Tab(contentType: .blank)
        var selected = CoreBrowser.Tab(contentType: .blank)
        selected.previewData = Data([1, 2, 3])
        let service = FakeTabsDataService(tabs: [other, selected], selectedTabId: selected.id)
        let useCase = ReplaceSelectedTabUseCaseImpl(service)

        try await useCase.execute(input: .topSites)

        let updated = await service.updatedTabs
        #expect(updated.count == 1)
        #expect(updated.first?.id == selected.id)
        #expect(updated.first?.contentType == .topSites)
        #expect(updated.first?.previewData == nil)
        let tabs = await service.currentTabs()
        #expect(tabs.map(\.id) == [other.id, selected.id])
        #expect(tabs[1].contentType == .topSites)
    }

    @Test func replaceWithSameContentDoesNotWrite() async throws {
        var selected = CoreBrowser.Tab(contentType: .topSites)
        selected.previewData = Data([1])
        let service = FakeTabsDataService(tabs: [selected], selectedTabId: selected.id)
        let useCase = ReplaceSelectedTabUseCaseImpl(service)

        try await useCase.execute(input: .topSites)

        #expect(await service.updatedTabs.isEmpty)
        #expect(await service.currentTabs().first?.previewData == Data([1]))
    }

    @Test func replaceWithoutResolvableSelectionFails() async throws {
        let only = CoreBrowser.Tab(contentType: .blank)
        let service = FakeTabsDataService(tabs: [only], selectedTabId: CoreBrowser.Tab.ID())
        let useCase = ReplaceSelectedTabUseCaseImpl(service)

        do {
            try await useCase.execute(input: .topSites)
            Issue.record("Expected replace to fail when the selected tab is missing")
        } catch AppError.tabsServiceError(.selectedNotFound) {
            // expected
        }
        #expect(await service.updatedTabs.isEmpty)
    }
}
