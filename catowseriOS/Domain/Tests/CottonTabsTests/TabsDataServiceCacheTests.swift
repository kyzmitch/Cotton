//
//  TabsDataServiceCacheTests.swift
//  CottonTabsTests
//

import CoreBrowser
import CottonBase
import Foundation
import GenericServiceKit
import Testing
@testable import CottonTabs

struct TabsDataServiceCacheTests {
    @Test(arguments: [Tab.ContentType.blank, .topSites])
    func lateNavigationDoesNotOverwriteSelectedStaticTab(contentType: Tab.ContentType) async throws {
        let loadingTab = Tab(contentType: .site(try makeSite(path: "loading")))
        let staticTab = Tab(contentType: contentType)
        let repository = FakeTabsRepository(tabs: [loadingTab, staticTab], selectedTabId: loadingTab.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let completedContent: Tab.ContentType = .site(try makeSite(path: "finished"))

        _ = await service.sendCommand(.selectTab(staticTab), nil)

        let replaced = await service.sendCommand(
            .replaceContent(completedContent, expectedSiteTabID: loadingTab.id), nil
        )
        let preview = await service.sendCommand(
            .updateSelectedTabPreview(Data([1, 2, 3]), expectedSiteTabID: loadingTab.id), nil
        )
        let replacedTabs = try finishedTabs(replaced.allTabs)
        let previewTabs = try finishedTabs(preview.allTabs)
        #expect(replacedTabs.map(\.contentType) == [loadingTab.contentType, contentType])
        #expect(previewTabs[1].previewData == nil)
        #expect(try finishedIdentifier(preview.selectedTabId) == staticTab.id)

        // The guard must also reject the originating ID if it is now static.
        let sameID = await service.sendCommand(
            .replaceContent(completedContent, expectedSiteTabID: staticTab.id), nil
        )
        #expect(try finishedTabs(sameID.allTabs)[1].contentType == contentType)
        let sameIDPreview = await service.sendCommand(
            .updateSelectedTabPreview(Data([1, 2, 3]), expectedSiteTabID: staticTab.id), nil
        )
        #expect(try finishedTabs(sameIDPreview.allTabs)[1].previewData == nil)

        // Explicit navigation from Top Sites or blank must still work.
        let explicit = await service.sendCommand(.replaceContent(completedContent), nil)
        #expect(try finishedTabs(explicit.allTabs)[1].contentType == completedContent)
    }

    @Test func navigationUpdatesOnlyTheMatchingSelectedSiteTab() async throws {
        let loadingTab = Tab(contentType: .site(try makeSite(path: "loading")))
        let otherTab = Tab(contentType: .site(try makeSite(path: "other")))
        let repository = FakeTabsRepository(tabs: [loadingTab, otherTab], selectedTabId: loadingTab.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let completedContent: Tab.ContentType = .site(try makeSite(path: "finished"))
        let screenshot = Data([1, 2, 3])

        _ = await service.sendCommand(.selectTab(otherTab), nil)
        let stale = await service.sendCommand(
            .replaceContent(completedContent, expectedSiteTabID: loadingTab.id), nil
        )
        #expect(try finishedTabs(stale.allTabs)[1].contentType == otherTab.contentType)
        let stalePreview = await service.sendCommand(
            .updateSelectedTabPreview(screenshot, expectedSiteTabID: loadingTab.id), nil
        )
        #expect(try finishedTabs(stalePreview.allTabs)[1].previewData == nil)

        _ = await service.sendCommand(.selectTab(loadingTab), nil)
        let replaced = await service.sendCommand(
            .replaceContent(completedContent, expectedSiteTabID: loadingTab.id), nil
        )
        #expect(try finishedTabs(replaced.allTabs)[0].contentType == completedContent)
        let preview = await service.sendCommand(
            .updateSelectedTabPreview(screenshot, expectedSiteTabID: loadingTab.id), nil
        )
        #expect(try finishedTabs(preview.allTabs)[0].previewData == screenshot)
    }

    private func makeSite(path: String) throws -> Site {
        let domain = try DomainName(input: "www.example.com")
        let urlInfo = URLInfo(scheme: .https, path: path, query: nil, domainName: domain, ipAddress: nil)
        let settings = Site.Settings(
            isPrivate: false,
            blockPopups: true,
            isJSEnabled: false,
            canLoadPlugins: false
        )
        return Site.create(urlInfo: urlInfo, settings: settings)
    }

    @Test func initialAllTabsLoadIsSingleFlightAndNotifiesObservers() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let observer = await MainActor.run { RecordingTabsObserver() }
        await service.attach(observer, notify: true)

        async let first = service.sendCommand(.getAllTabs, nil)
        async let second = service.sendCommand(.getAllTabs, nil)
        let firstData = await first
        let secondData = await second

        #expect(await repository.fetchAllCount == 1)
        let firstTabs = try finishedTabs(firstData.allTabs)
        let secondTabs = try finishedTabs(secondData.allTabs)
        #expect(firstTabs.map(\.id) == [existing.id])
        #expect(secondTabs.map(\.id) == [existing.id])
        #expect(await observer.initializedTabs.map(\.id) == [existing.id])
    }

    @Test func failedInitRetryCoalescesConcurrentGetAllTabs() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        await repository.setFetchAllError(NSError(domain: "test", code: 1))
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        #expect(await repository.fetchAllCount == 1)

        await repository.setFetchAllError(nil)
        let gate = AsyncGate()
        await repository.setFetchAllGate(gate)

        async let first = service.sendCommand(.getAllTabs, nil)
        await gate.waitForEntry()
        async let second = service.sendCommand(.getAllTabs, nil)
        await gate.open()
        let firstData = await first
        let secondData = await second

        #expect(await repository.fetchAllCount == 2)
        #expect(try finishedTabs(firstData.allTabs).map(\.id) == [existing.id])
        #expect(try finishedTabs(secondData.allTabs).map(\.id) == [existing.id])
    }

    @Test func selectedTabIdPreSeedFallsBackWhenRepositoryFails() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let defaultId = Tab.ID()
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        await repository.setFetchSelectedError(NSError(domain: "test", code: 2))
        let positioning = FakeTabsStates(defaultSelectedTabId: defaultId)
        let service = await TabsDataService(repository, positioning, nil)

        let data = await service.sendCommand(.getSelectedTabId, nil)
        #expect(try finishedTabs(data.allTabs).map(\.id) == [existing.id])
        #expect(try finishedIdentifier(data.selectedTabId) == defaultId)
        #expect(await repository.fetchSelectedCount == 1)
        guard case .finished(let output) = data.selectedTabId else {
            Issue.record("selectedTabId should be finished after fallback")
            return
        }
        if case .failure = output {
            Issue.record("selectedTabId must not be .failure after a repository miss")
        }
    }

    @Test func addTabWaitsForInProgressAllTabsThenAdds() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        await repository.setFetchAllError(NSError(domain: "test", code: 3))
        let service = await TabsDataService(repository, FakeTabsStates(), nil)

        await repository.setFetchAllError(nil)
        let gate = AsyncGate()
        await repository.setFetchAllGate(gate)
        let newTab = CoreBrowser.Tab(contentType: .blank)

        async let load = service.sendCommand(.getAllTabs, nil)
        await gate.waitForEntry()
        async let add = service.sendCommand(.addTab(newTab, select: true), nil)
        await gate.open()
        let addData = await add
        _ = await load

        #expect(try finishedIndex(addData.tabAdded) == 1)
        let tabs = try finishedTabs(addData.allTabs)
        #expect(tabs.map(\.id) == [existing.id, newTab.id])
    }

    @Test func overlappingAddTabCommandsSerializeThroughSharedLock() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let gate = AsyncGate()
        await repository.setAddGate(gate)
        let firstTab = CoreBrowser.Tab(contentType: .blank)
        let secondTab = CoreBrowser.Tab(contentType: .blank)

        async let first = service.sendCommand(.addTab(firstTab, select: true), nil)
        await gate.waitForEntry()
        async let second = service.sendCommand(.addTab(secondTab, select: true), nil)
        await gate.open()
        let firstData = await first
        let secondData = await second

        #expect(await repository.addCount == 2)
        let firstIndex = try finishedIndex(firstData.tabAdded)
        let secondIndex = try finishedIndex(secondData.tabAdded)
        #expect(firstIndex == 1)
        #expect(secondIndex == 2)
        #expect(secondIndex != firstIndex)
        let tabs = try finishedTabs(secondData.allTabs)
        #expect(Set(tabs.map(\.id)) == Set([existing.id, firstTab.id, secondTab.id]))
    }

    @Test func closeTabWaitsForInFlightAddThenMutatesPostAddCache() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        let service = await TabsDataService(repository, FakeTabsStates(), nil)
        let gate = AsyncGate()
        await repository.setAddGate(gate)
        let added = CoreBrowser.Tab(contentType: .blank)

        async let add = service.sendCommand(.addTab(added, select: true), nil)
        await gate.waitForEntry()
        async let close = service.sendCommand(.closeTab(existing), nil)
        await gate.open()
        _ = await add
        let closeData = await close

        guard case .finished(let closed) = closeData.tabClosed,
              case .success = closed else {
            Issue.record("Expected close to succeed after waiting for add")
            return
        }
        let tabs = try finishedTabs(closeData.allTabs)
        #expect(tabs.map(\.id) == [added.id])
        #expect(!tabs.contains(where: { $0.id == existing.id }))
    }

    @Test func delayedAddNotificationDoesNotHoldMutationLock() async throws {
        let existing = CoreBrowser.Tab(contentType: .blank)
        let repository = FakeTabsRepository(tabs: [existing], selectedTabId: existing.id)
        let positioning = FakeTabsStates(addSpeed: .after(.seconds(30)))
        let service = await TabsDataService(repository, positioning, nil)
        let gate = AsyncGate()
        await repository.setAddGate(gate)
        let added = CoreBrowser.Tab(contentType: .blank)
        let addCompletion = CompletionFlag()

        let add = Task {
            let data = await service.sendCommand(.addTab(added, select: true), nil)
            await addCompletion.markDone()
            return data
        }
        await gate.waitForEntry()
        async let select = service.sendCommand(.selectTab(existing), nil)
        await gate.open()
        let selectData = await select

        #expect(await !addCompletion.isDone)
        #expect(try finishedIdentifier(selectData.selectedTabId) == existing.id)
        add.cancel()
        let addData = await add.value
        #expect(try finishedIndex(addData.tabAdded) == 1)
        #expect(try finishedTabs(addData.allTabs).map(\.id) == [existing.id, added.id])
        let finalData = await service.sendCommand(.getSelectedTabId, nil)
        #expect(try finishedIdentifier(finalData.selectedTabId) == existing.id)
    }
}

private actor CompletionFlag {
    private(set) var isDone = false

    func markDone() {
        isDone = true
    }
}

private func finishedTabs(_ data: AllTabsData) throws -> [CoreBrowser.Tab] {
    guard case .finished(let output) = data, case .success(let tabs) = output else {
        throw TestFailure("expected finished allTabs, got \(data)")
    }
    return tabs
}

private func finishedIdentifier(_ data: SelectedTabData) throws -> CoreBrowser.Tab.ID {
    guard case .finished(let output) = data, case .success(let identifier) = output else {
        throw TestFailure("expected finished selectedTabId, got \(data)")
    }
    return identifier
}

private func finishedIndex(_ data: AddTabData) throws -> TabIndex {
    guard case .finished(let output) = data, case .success(let index) = output else {
        throw TestFailure("expected finished tabAdded, got \(data)")
    }
    return index
}

private struct TestFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) {
        self.description = description
    }
}
