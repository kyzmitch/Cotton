//
//  CloseAllTabsUseCaseTests.swift
//  CottonUseCasesTests
//

import CoreBrowser
import CottonUseCases
import Testing

struct CloseAllTabsUseCaseTests {
    @Test func closeAllLeavesOneSelectedDefaultTab() async throws {
        let tabA = CoreBrowser.Tab(contentType: .topSites)
        let tabB = CoreBrowser.Tab(contentType: .homepage)
        let service = FakeTabsDataService(tabs: [tabA, tabB], selectedTabId: tabB.id)
        let strategy = FakeTabSelectionStrategy(makeTabActiveAfterAdding: true)
        let useCase = CloseAllTabsUseCaseImpl(
            service,
            AddTabUseCaseImpl(service, strategy),
            SelectTabUseCaseImpl(service),
            FakeTabsStates()
        )

        try await useCase.execute(input: ())

        let tabs = await service.currentTabs()
        let selectedId = await service.currentSelectedTabId()
        #expect(tabs.count == 1)
        #expect(!tabs.contains(where: { $0.id == tabA.id || $0.id == tabB.id }))
        #expect(tabs.first?.contentType == .blank)
        #expect(selectedId == tabs.first?.id)
    }

    @Test func closeAllSelectsReplacementWhenAddStrategyDoesNotActivate() async throws {
        let tabA = CoreBrowser.Tab(contentType: .blank)
        let service = FakeTabsDataService(tabs: [tabA], selectedTabId: tabA.id)
        let strategy = FakeTabSelectionStrategy(makeTabActiveAfterAdding: false)
        let useCase = CloseAllTabsUseCaseImpl(
            service,
            AddTabUseCaseImpl(service, strategy),
            SelectTabUseCaseImpl(service),
            FakeTabsStates()
        )

        try await useCase.execute(input: ())

        let tabs = await service.currentTabs()
        let selectedId = await service.currentSelectedTabId()
        #expect(tabs.count == 1)
        #expect(selectedId == tabs.first?.id)
        #expect(selectedId != tabA.id)
    }

    @Test func closeAllThrowsWhenReplacementCannotBeAdded() async throws {
        let tabA = CoreBrowser.Tab(contentType: .blank)
        let service = FakeTabsDataService(tabs: [tabA], selectedTabId: tabA.id)
        let addUseCase = FakeAddTabUseCase()
        addUseCase.executeHandler = { _ in throw AddFailure() }
        let selectUseCase = FakeSelectTabUseCase()
        let useCase = CloseAllTabsUseCaseImpl(
            service,
            addUseCase,
            selectUseCase,
            FakeTabsStates()
        )

        await #expect(throws: AddFailure.self) {
            try await useCase.execute(input: ())
        }
        #expect(addUseCase.executeCalls.count == 1)
        #expect(selectUseCase.executeCalls.isEmpty)
    }
}

private struct AddFailure: Error {}
