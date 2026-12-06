//
//  TabsDataServiceWriteTests.swift
//  CottonTabsTests
//

import CoreBrowser
import Foundation
import GenericServiceKit
import Testing
@testable import CottonTabs

struct TabsDataServiceWriteTests {
    @Test func closeAllPublishesEmptyListWithoutInsertingTab() async throws {
        let tabA = CoreBrowser.Tab(contentType: .blank)
        let tabB = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [tabA, tabB], selectedTabId: tabB.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let observer = await MainActor.run { RecordingTabsObserver() }
        await service.attach(observer, notify: false)

        let data = await service.sendCommand(.closeAll, nil)

        guard case .finished(let output) = data.allTabsClosed, case .success = output else {
            Issue.record("Expected close-all to succeed, got \(data.allTabsClosed)")
            return
        }
        guard case .finished(.success(let tabs)) = data.allTabs,
              case .finished(.success(let count)) = data.tabsCount else {
            Issue.record("Expected finished allTabs and tabsCount")
            return
        }
        #expect(tabs.isEmpty)
        #expect(count == 0)
        #expect(await repository.addCount == 0)
        #expect(await observer.addedTabs.isEmpty)
    }

    @Test func updateTabPersistsGivenTabAndNotifiesObservers() async throws {
        let other = CoreBrowser.Tab(contentType: .blank)
        var target = CoreBrowser.Tab(contentType: .blank)
        target.previewData = Data([1])
        let repository = FakeTabsRepository(tabs: [other, target], selectedTabId: target.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let observer = await MainActor.run { RecordingTabsObserver() }
        await service.attach(observer, notify: false)
        var updated = target
        updated.contentType = .topSites

        let data = await service.sendCommand(.updateTab(updated), nil)

        guard case .finished(.success) = data.tabContentReplaced else {
            Issue.record("Expected update to succeed, got \(data.tabContentReplaced)")
            return
        }
        guard case .finished(.success(let tabs)) = data.allTabs else {
            Issue.record("Expected finished allTabs")
            return
        }
        #expect(tabs.map(\.id) == [other.id, target.id])
        #expect(tabs[1].contentType == .topSites)
        // The service stores the tab as given; clearing the preview is the use case's job.
        #expect(tabs[1].previewData == Data([1]))
        let stored = repository.updatedTabs.all
        #expect(stored.map(\.id) == [target.id])
        #expect(stored.first?.contentType == .topSites)
        let replaced = await observer.replacedTabs
        #expect(replaced.count == 1)
        #expect(replaced.first?.tab.id == target.id)
        #expect(replaced.first?.index == 1)
    }

    @Test func updateTabFailsForMissingTab() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let missing = CoreBrowser.Tab(contentType: .topSites)

        let data = await service.sendCommand(.updateTab(missing), nil)

        guard case .finished(.failure(.selectedNotFound)) = data.tabContentReplaced else {
            Issue.record("Expected .selectedNotFound, got \(data.tabContentReplaced)")
            return
        }
        guard case .finished(.success(let tabs)) = data.allTabs else {
            Issue.record("Expected finished allTabs")
            return
        }
        #expect(tabs == [existing])
    }
}
