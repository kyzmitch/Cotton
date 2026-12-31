//
//  TabsListManager.swift
//  CottonDataServices
//
//  Created by Andrei Ermoshin on 28/01/2019.
//  Copyright © 2019 Cotton (former Catowser). All rights reserved.
//

import AutoMockable
import CoreBrowser
import GenericServiceKit
import Foundation
import CottonDependencyAssembly
import CottonLogs

/// Tabs list data service which can be used as a subject for observers.
actor TabsDataService: TabsDataServiceProtocol {

    typealias UUIDStream = AsyncStream<Tab.ID>
    typealias IntStream = AsyncStream<Int>

    /// Async stream for the selected tab id instead of using Combine's @Published
    private var selectedTabIdStream: UUIDStream!
    /// Async's stream continuation to notify about new id
    private var selectedTabIdInput: UUIDStream.Continuation!
    /// Tabs count stream
    private var tabsCountStream: IntStream!
    /// Tabs count input for the async stream
    private var tabsCountInput: IntStream.Continuation!
    /// Database interface
    private let tabsRepository: TabsRepository
    /// Default positioning settings
    private let positioning: TabsStatesInterface
    /// A list of observers, usually some views which need to observer tabs count or changes to the tabs list
    private var tabObservers: [TabsObserverProxy]
    /// A subject for observing. Should be optional to be able to support iOS < 17.0
    private let tabsSubject: TabsDataSubjectProtocol?
    /// Type of observation, should be passed from the client app, change should require restart
    /// because subscribing usually happens in init or viewDidLoad during app start.
    private let observingType: ObservingApiType
    /// Service data
    public var serviceData: ServiceData
    /// Shared wait-then-start lock for every mutation that writes `allTabs` / `selectedTabId`.
    private var mutationLock: CommandExecutionData<Void, Void, TabsListError> = .notStarted

    /// tabs computed property
    var tabs: [CoreBrowser.Tab] {
        guard
            case let .finished(allTabsValue) = serviceData.allTabs,
            case let .success(tabs) = allTabsValue
        else {
            fatalError("Fail to fetch tabs array")
        }
        return tabs
    }

    /// Selected tab id computed property
    var selectedTabIdentifier: CoreBrowser.Tab.ID {
        guard
            case let .finished(value) = serviceData.selectedTabId,
            case let .success(identifier) = value
        else {
            return positioning.defaultSelectedTabId
        }
        return identifier
    }

    init(
        _ tabsRepository: TabsRepository,
        _ positioning: TabsStatesInterface,
        _ tabsSubject: TabsDataSubjectProtocol?,
        _ observingType: ObservingApiType = .observerDesignPattern
    ) async {
        self.tabsRepository = tabsRepository
        self.positioning = positioning
        self.tabsSubject = tabsSubject
        self.tabObservers = []
        self.observingType = observingType
        serviceData = .init()
        serviceData.selectedTabId = .finished(
            output: .success(
                positioning.defaultSelectedTabId
            )
        )

        #if swift(>=5.9)
        let (tabIdStream, tabIdContinuation) = AsyncStream.makeStream(of: Tab.ID.self)
        selectedTabIdStream = tabIdStream
        selectedTabIdInput = tabIdContinuation
        tabIdContinuation.yield(positioning.defaultSelectedTabId)
        let (countStream, countContinuation) = AsyncStream.makeStream(of: Int.self)
        tabsCountStream = countStream
        tabsCountInput = countContinuation
        #else
        self.selectedTabIdStream = UUIDStream { continuation in
            // A hack to be able to send values outside of the closure
            selectedTabIdInput = continuation
            continuation.yield(positioning.defaultSelectedTabId)
        }
        self.tabsCountStream = IntStream { continuation in
            tabsCountInput = continuation
        }
        #endif

        subscribeForTabsCountChange()
        subscribeForSelectedTabIdChange()

        do {
            try await fetchTabs()
        } catch {
            if ProcessInfo.unitTesting {
                CottonLogger.tabs.fault("Failed to init tabs data service: \(error)")
            } else {
                fatalError("Failed to init tabs data service: \(error)")
            }
        }
    }

    public func sendCommand(
        _ command: Command,
        _ input: ServiceData? = nil
    ) async -> ServiceData {
        switch command {
        case .getTabsCount:
            return handleTabsCountCommand()
        case .getSelectedTabId:
            return handleSelectedTabIdCommand()
        case .getAllTabs:
            return await handleFetchAllTabsCommand()
        case .addTab(let value, let select):
            return await handleAddTabCommand(value, select: select)
        case .closeTab(let value):
            return await handleCloseTabCommand(value)
        case .closeTabWithId(let value):
            return await handleCloseTabWithIdCommand(value)
        case .closeAll:
            return await handleCloseAllCommand()
        case .selectTab(let value):
            return await handleSelectTabCommand(value)
        case .updateTab(let value):
            return await handleUpdateTabCommand(value)
        case .replaceContent(let value, let expectedSiteTabID):
            return await handleReplaceTabContentCommand(value, expectedSiteTabID)
        case .updateSelectedTabPreview(let value, let expectedSiteTabID):
            return await handleUpdateSelectedTabPreviewCommand(value, expectedSiteTabID)
        }
    }
}

// MARK: - Main actor methods

private extension TabsDataService {
    /// If addedIndex is nil then it is an initial load
    @MainActor func notifyAboutNewTabs(
        _ tabs: [CoreBrowser.Tab],
        _ addedIndex: Int?
    ) async {
        guard let tabsSubject else {
            return
        }
        tabsSubject.tabs = tabs
        tabsSubject.addedTabIndex = addedIndex
    }

    @MainActor func notifyAboutClearedTabs() async {
        tabsSubject?.tabs.removeAll()
    }

    @MainActor func notifyAboutNewSelectedTab(
        _ tabId: CoreBrowser.Tab.ID
    ) async {
        tabsSubject?.selectedTabId = tabId
    }

    @MainActor func notifyAboutReplacedTab(
        at tabIndex: Int,
        newTab: CoreBrowser.Tab
    ) async {
        guard let tabsSubject else {
            return
        }
        tabsSubject.tabs[tabIndex] = newTab
        tabsSubject.replacedTabIndex = tabIndex
    }
}

// MARK: - Private functions

private extension TabsDataService {
    func handleTabsCountCommand() -> TabsServiceData {
        return serviceData
    }

    func handleSelectedTabIdCommand() -> TabsServiceData {
        return serviceData
    }

    func handleFetchAllTabsCommand() async -> TabsServiceData {
        do {
            _ = try await fetchAllTabs()
        } catch {
            // Failure is already stored on `allTabs` / `tabsCount`.
            CottonLogger.tabs.debug("Failed to fetch all tabs: \(error)")
        }
        return serviceData
    }

    func handleAddTabCommand(
        _ tab: CoreBrowser.Tab,
        select: Bool
    ) async -> TabsServiceData {
        let (data, delayedNotification) = await waitThenRunMutation {
            await self.performAddTab(tab, select: select)
        }
        // Waiting for the add animation must not hold the mutation lock.
        if let delayedNotification {
            await notifyObserversAfterDelay(delayedNotification)
        }
        return data
    }

    func performAddTab(
        _ tab: CoreBrowser.Tab,
        select: Bool
    ) async -> (TabsServiceData, DelayedTabAddedNotification?) {
        let positionType = await positioning.addPosition
        var tabs: [CoreBrowser.Tab]
        let selectedTabIdentifier: CoreBrowser.Tab.ID
        do {
            tabs = try await resolvedAllTabs()
            selectedTabIdentifier = await resolvedSelectedTabId()
        } catch let error as TabsListError {
            serviceData.tabAdded = .finished(output: .failure(error))
            return (serviceData, nil)
        } catch {
            serviceData.tabAdded = .finished(output: .failure(.noAnyTabs))
            return (serviceData, nil)
        }
        let newIndex = positionType.addTab(tab, to: &tabs, selectedTabIdentifier)
        if observingType.isSystemObservation {
            await notifyAboutNewTabs(tabs, newIndex)
        } else {
            tabsCountInput.yield(tabs.count)
        }
        do {
            let addedTab = try await tabsRepository.add(tab, select: select)
            serviceData.tabAdded = .finished(output: .success(newIndex))
            // update state with new tabs array (+ 1 new tab)
            serviceData.allTabs = .finished(output: .success(tabs))
            if select {
                serviceData.selectedTabId = .finished(output: .success(addedTab.id))
            }
            let delayedNotification = await handleTabAdded(addedTab, index: newIndex, select: select)
            return (serviceData, delayedNotification)
        } catch {
            // It doesn't matter, on view level it must be added right away
            CottonLogger.tabs.error("Failed to add this tab to cache: \(error)")
            serviceData.tabAdded = .finished(output: .failure(.repositoryFailure(error as NSError)))
            return (serviceData, nil)
        }
    }

    func handleCloseTabCommand(_ tab: CoreBrowser.Tab) async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performCloseTab(tab)
        }
    }

    func performCloseTab(_ tab: CoreBrowser.Tab) async -> TabsServiceData {
        do {
            _ = try await resolvedAllTabs()
            let removedTabs = try await tabsRepository.remove(tabs: [tab])
            guard let removedTab = removedTabs.first else {
                throw TabsListError.failToRemoveTab
            }
            try await handleCachedTabRemove(removedTab)
            // Selection after close is owned by CloseTabUseCase; service only persists removal.
            serviceData.tabClosed = .finished(output: .success(nil))
        } catch let error as TabsListError {
            CottonLogger.tabs.error("Failure to remove tab from cache: \(error)")
            serviceData.tabClosed = .finished(output: .failure(error))
        } catch {
            // tab view should be removed immediately on view level anyway
            CottonLogger.tabs.error("Failure to remove tab from cache: \(error)")
            serviceData.tabClosed = .finished(
                output: .failure(.repositoryFailure(error as NSError))
            )
        }
        return serviceData
    }

    func handleCloseTabWithIdCommand(_ tabId: Tab.ID) async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performCloseTabWithId(tabId)
        }
    }

    func performCloseTabWithId(_ tabId: Tab.ID) async -> TabsServiceData {
        let tabs: [CoreBrowser.Tab]
        do {
            tabs = try await resolvedAllTabs()
        } catch let error as TabsListError {
            serviceData.tabClosed = .finished(output: .failure(error))
            return serviceData
        } catch {
            serviceData.tabClosed = .finished(output: .failure(.noAnyTabs))
            return serviceData
        }
        let tabToRemove = tabs.first(where: { $0.id == tabId })
        guard let tabToRemove else {
            serviceData.tabClosed = .finished(output: .success(tabId))
            return serviceData
        }
        return await performCloseTab(tabToRemove)
    }

    func handleCloseAllCommand() async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performCloseAll()
        }
    }

    func performCloseAll() async -> TabsServiceData {
        let tabsCopy: [CoreBrowser.Tab]
        do {
            tabsCopy = try await resolvedAllTabs()
        } catch let error as TabsListError {
            serviceData.allTabsClosed = .finished(output: .failure(error))
            return serviceData
        } catch {
            serviceData.allTabsClosed = .finished(output: .failure(.noAnyTabs))
            return serviceData
        }
        do {
            // because `tabs` field isolated to data service actor
            // and observer is another actor (main)
            //
            // workaround at https://forums.swift.org/t/
            // why-does-sending-a-sendable-value-risk-causing-data-races/73074/4
            //
            // need to create a local copy to unlink data from the actor
            _ = try await tabsRepository.remove(tabs: tabsCopy)
        } catch {
            CottonLogger.tabs.error("Failure to remove all tabs: \(error)")
            serviceData.allTabsClosed = .finished(
                output: .failure(.repositoryFailure(error as NSError))
            )
            return serviceData
        }
        serviceData.allTabs = .finished(output: .success([]))
        serviceData.tabsCount = .finished(output: .success(0))
        if observingType.isSystemObservation {
            await notifyAboutClearedTabs()
        } else {
            tabsCountInput.yield(0)
        }
        let void: Void = ()
        serviceData.allTabsClosed = .finished(output: .success(void))
        return serviceData
    }

    func handleSelectTabCommand(_ tab: CoreBrowser.Tab) async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performSelectTab(tab)
        }
    }

    func performSelectTab(_ tab: CoreBrowser.Tab) async -> TabsServiceData {
        let selectedTabIdentifier = await resolvedSelectedTabId()
        do {
            let identifier = try await tabsRepository.select(tab: tab)
            let void: Void = ()
            guard identifier != selectedTabIdentifier else {
                CottonLogger.tabs.warning("Tab is already selected")
                serviceData.tabSelected = .finished(output: .success(void))
                return serviceData
            }
            serviceData.selectedTabId = .finished(output: .success(identifier))
            serviceData.tabSelected = .finished(output: .success(void))
            if observingType.isSystemObservation {
                await notifyAboutNewSelectedTab(identifier)
            } else {
                selectedTabIdInput.yield(identifier)
            }
        } catch {
            CottonLogger.tabs.error("Failed to select tab with id \(tab.id) \(error)")
            serviceData.tabSelected = .finished(output: .failure(.repositoryFailure(error as NSError)))
        }
        return serviceData
    }

    func handleUpdateTabCommand(_ tab: CoreBrowser.Tab) async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performUpdateTab(tab)
        }
    }

    func performUpdateTab(_ newTab: CoreBrowser.Tab) async -> TabsServiceData {
        var tabs: [CoreBrowser.Tab]
        do {
            tabs = try await resolvedAllTabs()
        } catch let error as TabsListError {
            serviceData.tabContentReplaced = .finished(output: .failure(error))
            return serviceData
        } catch {
            serviceData.tabContentReplaced = .finished(output: .failure(.noAnyTabs))
            return serviceData
        }
        guard let tabIndex = tabs.element(by: newTab.id)?.index else {
            serviceData.tabContentReplaced = .finished(output: .failure(.selectedNotFound))
            return serviceData
        }
        let void: Void = ()
        do {
            _ = try tabsRepository.update(tab: newTab)
            tabs[tabIndex] = newTab
            serviceData.allTabs = .finished(output: .success(tabs))
            if observingType.isSystemObservation {
                await notifyAboutReplacedTab(at: tabIndex, newTab: newTab)
            } else {
                // Need to notify observers to allow them to update title for tab view
                removeWeakObserversIfNeeded()
                for observer in tabObservers {
                    await observer.tabDidReplace(newTab, at: tabIndex)
                }
            }
            serviceData.tabContentReplaced = .finished(output: .success(void))
            return serviceData
        } catch {
            CottonLogger.tabs.error("Failed to update tab content to storage \(error)")
            serviceData.tabContentReplaced = .finished(output: .failure(.repositoryFailure(error as NSError)))
            return serviceData
        }
    }

    func handleReplaceTabContentCommand(
        _ tabContent: CoreBrowser.Tab.ContentType,
        _ expectedSiteTabID: Tab.ID?
    ) async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performReplaceTabContent(tabContent, expectedSiteTabID)
        }
    }

    func performReplaceTabContent(
        _ tabContent: CoreBrowser.Tab.ContentType,
        _ expectedSiteTabID: Tab.ID?
    ) async -> TabsServiceData {
        let selectedTabIdentifier = await resolvedSelectedTabId()
        var tabs: [CoreBrowser.Tab]
        do {
            tabs = try await resolvedAllTabs()
        } catch let error as TabsListError {
            serviceData.tabContentReplaced = .finished(output: .failure(error))
            return serviceData
        } catch {
            serviceData.tabContentReplaced = .finished(output: .failure(.noAnyTabs))
            return serviceData
        }
        guard let tabTuple = tabs.element(by: selectedTabIdentifier) else {
            serviceData.tabContentReplaced = .finished(output: .failure(.selectedNotFound))
            return serviceData
        }
        let void: Void = ()
        if let expectedSiteTabID,
           expectedSiteTabID != selectedTabIdentifier || tabTuple.tab.contentType.isStatic {
            serviceData.tabContentReplaced = .finished(output: .success(void))
            return serviceData
        }
        guard tabTuple.tab.contentType != tabContent else {
            serviceData.tabContentReplaced = .finished(output: .success(void))
            return serviceData
        }
        var newTab = tabTuple.tab
        let tabIndex = tabTuple.index
        newTab.contentType = tabContent
        newTab.previewData = nil
        do {
            _ = try tabsRepository.update(tab: newTab)
            tabs[tabIndex] = newTab
            serviceData.allTabs = .finished(output: .success(tabs))
            if observingType.isSystemObservation {
                await notifyAboutReplacedTab(at: tabIndex, newTab: newTab)
            } else {
                removeWeakObserversIfNeeded()
                for observer in tabObservers {
                    await observer.tabDidReplace(newTab, at: tabIndex)
                }
            }
            serviceData.tabContentReplaced = .finished(output: .success(void))
            return serviceData
        } catch {
            CottonLogger.tabs.error("Failed to update tab content to storage \(error)")
            serviceData.tabContentReplaced = .finished(output: .failure(.repositoryFailure(error as NSError)))
            return serviceData
        }
    }

    func handleUpdateSelectedTabPreviewCommand(
        _ image: Data?,
        _ expectedSiteTabID: Tab.ID?
    ) async -> TabsServiceData {
        await waitThenRunMutation {
            await self.performUpdateSelectedTabPreview(image, expectedSiteTabID)
        }
    }

    func performUpdateSelectedTabPreview(
        _ image: Data?,
        _ expectedSiteTabID: Tab.ID?
    ) async -> TabsServiceData {
        let selectedTabIdentifier = await resolvedSelectedTabId()
        let defaultValue = positioning.defaultSelectedTabId
        guard selectedTabIdentifier != defaultValue else {
            serviceData.tabPreviewUpdated = .finished(output: .failure(.onlyDefaultTabPresent))
            return serviceData
        }
        var tabs: [CoreBrowser.Tab]
        do {
            tabs = try await resolvedAllTabs()
        } catch let error as TabsListError {
            serviceData.tabPreviewUpdated = .finished(output: .failure(error))
            return serviceData
        } catch {
            serviceData.tabPreviewUpdated = .finished(output: .failure(.noAnyTabs))
            return serviceData
        }
        guard let tabTuple = tabs.element(by: selectedTabIdentifier) else {
            serviceData.tabPreviewUpdated = .finished(output: .failure(.selectedNotFound))
            return serviceData
        }
        if let expectedSiteTabID,
           expectedSiteTabID != selectedTabIdentifier || tabTuple.tab.contentType.isStatic {
            serviceData.tabPreviewUpdated = .finished(output: .success(()))
            return serviceData
        }
        var tab = tabTuple.tab
        let tabIndex = tabTuple.index
        if case .site = tab.contentType, image == nil {
            serviceData.tabPreviewUpdated = .finished(output: .failure(.wrongTabContent))
            return serviceData
        }
        tab.previewData = image
        guard tabIndex >= 0 && tabIndex < tabs.count else {
            serviceData.tabPreviewUpdated = .finished(output: .failure(.wrongTabIndexToReplace))
            return serviceData
        }
        tabs[tabIndex] = tab
        serviceData.allTabs = .finished(output: .success(tabs))
        if observingType.isSystemObservation {
            await notifyAboutReplacedTab(at: tabIndex, newTab: tab)
        } else {
            // Most likely need to notify observers to allow them to update preview image?
            removeWeakObserversIfNeeded()
            for observer in tabObservers {
                await observer.tabDidReplace(tab, at: tabIndex)
            }
        }
        let void: Void = ()
        serviceData.tabPreviewUpdated = .finished(output: .success(void))
        return serviceData
    }

    func removeWeakObserversIfNeeded() {
        guard !tabObservers.isEmpty else {
            return
        }
        var indexToCopy = tabObservers.endIndex - 1
        // find first non-nil observer from the tail
        while true {
            guard tabObservers[indexToCopy].realSubject == nil else {
                break
            }
            indexToCopy -= 1
        }
        guard indexToCopy >= 0 else {
            // if all observers are nil, then do nothing
            return
        }
        var removedAmount = tabObservers.endIndex - indexToCopy
        // order of observers doesn't matter, so,
        // moving them from the tail of collection
        var foundNilObservers = false
        for pair in tabObservers.enumerated() where pair.element.realSubject == nil {
            foundNilObservers = true
            let elementToMove = tabObservers[indexToCopy]
            tabObservers[pair.offset] = elementToMove
            indexToCopy -= 1
            removedAmount += 1
        }
        if foundNilObservers {
            tabObservers.removeLast(removedAmount)
        }
    }
}

// MARK: - TabsSubject protocol conformance

extension TabsDataService: TabsSubject {
    public func attach(
        _ observer: TabsObserver,
        notify: Bool = false
    ) async {
        // need to check if observer is already attached
        for attachedObserver in tabObservers where attachedObserver.realSubject === observer {
            // found the same address, so that, the same observer
            // is already present in the subject
            return
        }
        // This is a new observer, need to add it.
        // Wrapping an observer to be able to store it by weak reference
        // 1). to avoid any reference cycles
        // 2). to avoid requirement to call `detach`
        let proxyWrapper = TabsObserverProxy(observer)
        tabObservers.append(proxyWrapper)
        guard notify else {
            return
        }
        await observer.updateTabsCount(with: tabs.count)
        // because `tabs` field isolated to data service actor
        // and observer is another actor (main)
        //
        // workaround at https://forums.swift.org/t/
        // why-does-sending-a-sendable-value-risk-causing-data-races/73074/4
        //
        // need to create a local copy to unlink data from the actor
        let tabsCopy = tabs
        await observer.initializeObserver(with: tabsCopy)
        let defaultValue = positioning.defaultSelectedTabId
        guard selectedTabIdentifier != defaultValue else {
            return
        }
        guard let tabTuple = tabs.element(by: selectedTabIdentifier) else {
            return
        }
        await observer.tabDidSelect(
            tabTuple.index,
            tabTuple.tab.contentType,
            tabTuple.tab.id
        )
    }
}

// MARK: - private functions

private extension TabsDataService {
    /// Notifies observers right away, or returns the notification to deliver
    /// after the configured delay once the mutation lock is released.
    func handleTabAdded(
        _ tab: CoreBrowser.Tab,
        index: Int,
        select: Bool
    ) async -> DelayedTabAddedNotification? {
        switch positioning.addSpeed {
        case .immediately:
            await notifyObserversAboutAddedTab(tab, index: index, select: select)
            return nil
        case .after(let interval):
            return DelayedTabAddedNotification(tab: tab, select: select, interval: interval)
        }
    }

    func notifyObserversAfterDelay(_ notification: DelayedTabAddedNotification) async {
        do {
            if #available(iOS 16, *) {
                try await Task.sleep(for: notification.interval.dispatchValue)
            } else {
                try await Task.sleep(nanoseconds: notification.interval.inNanoseconds)
            }
        } catch {
            CottonLogger.tabs.error("Failed to wait before adding a new tab: \(error)")
            return
        }
        // Other mutations may have run during the delay: skip a tab closed meanwhile,
        // use its current index, and don't override a selection made meanwhile.
        let tabId = notification.tab.id
        guard let tabTuple = (try? await resolvedAllTabs())?.element(by: tabId) else {
            return
        }
        let select = notification.select && selectedTabIdentifier == tabId
        await notifyObserversAboutAddedTab(tabTuple.tab, index: tabTuple.index, select: select)
    }

    /// can select new tab only after adding it, this is because corresponding view should be in the list
    func notifyObserversAboutAddedTab(
        _ tab: CoreBrowser.Tab,
        index: Int,
        select: Bool
    ) async {
        removeWeakObserversIfNeeded()
        for observer in tabObservers {
            await observer.tabDidAdd(tab, at: index)
        }
        guard select else {
            return
        }
        if observingType.isSystemObservation {
            await notifyAboutNewSelectedTab(tab.id)
        } else {
            selectedTabIdInput.yield(tab.id)
        }
    }

    /// Handles tab removal from in-memory cache. Selection after close is owned by `CloseTabUseCase`.
    func handleCachedTabRemove(
        _ tab: CoreBrowser.Tab
    ) async throws(TabsListError) {
        var tabs: [CoreBrowser.Tab]
        do {
            tabs = try await resolvedAllTabs()
        } catch let error as TabsListError {
            throw error
        } catch {
            throw .noAnyTabs
        }
        guard let closedTabIndex = tabs.firstIndex(of: tab) else {
            throw .closingNonExistingTab
        }
        tabs.remove(at: closedTabIndex)
        serviceData.allTabs = .finished(output: .success(tabs))
        serviceData.tabsCount = .finished(output: .success(tabs.count))
        if observingType.isSystemObservation {
            await notifyAboutNewTabs(tabs, nil)
        } else {
            tabsCountInput.yield(tabs.count)
        }
    }

    func fetchTabs() async throws {
        var tabs = try await fetchAllTabs()
        let selectedTabId: Tab.ID
        if tabs.isEmpty {
            let defaultContentType = await positioning.contentState
            let tab = CoreBrowser.Tab(contentType: defaultContentType)
            let savedTab = try await tabsRepository.add(tab, select: true)
            tabs = [savedTab]
            serviceData.allTabs = .finished(output: .success(tabs))
            serviceData.tabsCount = .finished(output: .success(tabs.count))
            selectedTabId = tab.id
            serviceData.selectedTabId = .finished(output: .success(selectedTabId))
        } else {
            selectedTabId = await fetchSelectedTabId(forceReloadPlaceholder: true)
        }
        if observingType.isSystemObservation {
            await notifyAboutNewTabs(tabs, nil)
            await notifyAboutNewSelectedTab(selectedTabId)
        } else {
            tabsCountInput.yield(tabs.count)
            selectedTabIdInput.yield(selectedTabId)
        }
    }

    func fetchAllTabs() async throws -> [CoreBrowser.Tab] {
        let operation: @Sendable () async throws -> [CoreBrowser.Tab] = { [tabsRepository] in
            do {
                return try await tabsRepository.fetchAllTabs()
            } catch {
                throw TabsListError.repositoryFailure(error as NSError)
            }
        }
        // `loadOrJoin` mutates a local copy across its await, so publish `.inProgress`
        // on `allTabs` and `tabsCount` first; reentrant callers then join this load,
        // and `loadOrJoin` below joins the same task instead of starting another.
        let (next, task) = serviceData.allTabs.startingOrJoiningLoad(operation: operation)
        serviceData.allTabs = next
        if let task {
            serviceData.tabsCount = .inProgress(InProgressTask {
                let loadedTabs = try await task.value
                return loadedTabs.count
            })
        }
        var allTabs = serviceData.allTabs
        do {
            let tabs = try await allTabs.loadOrJoin(operation: operation)
            serviceData.allTabs = allTabs
            serviceData.tabsCount = .finished(output: .success(tabs.count))
            return tabs
        } catch let error as TabsListError {
            serviceData.allTabs = allTabs
            serviceData.tabsCount = .finished(output: .failure(error))
            throw error
        }
    }

    func fetchSelectedTabId(forceReloadPlaceholder: Bool) async -> Tab.ID {
        let fallback = positioning.defaultSelectedTabId
        if forceReloadPlaceholder {
            if case .finished(let output) = serviceData.selectedTabId,
               case .success = output {
                serviceData.selectedTabId = .notStarted
            }
        }
        let operation: @Sendable () async throws -> Tab.ID = { [tabsRepository] in
            do {
                return try await tabsRepository.fetchSelectedTabId()
            } catch {
                return fallback
            }
        }
        // Publish `.inProgress` before awaiting so reentrant callers join this load
        // (see `fetchAllTabs`).
        let (next, _) = serviceData.selectedTabId.startingOrJoiningLoad(operation: operation)
        serviceData.selectedTabId = next
        var selectedTabId = serviceData.selectedTabId
        do {
            let identifier = try await selectedTabId.loadOrJoin(operation: operation)
            serviceData.selectedTabId = selectedTabId
            return identifier
        } catch {
            serviceData.selectedTabId = .finished(output: .success(fallback))
            return fallback
        }
    }

    func resolvedAllTabs() async throws -> [CoreBrowser.Tab] {
        switch serviceData.allTabs {
        case .inProgress(let task):
            do {
                let tabs = try await task.value
                serviceData.allTabs = .finished(output: .success(tabs))
                serviceData.tabsCount = .finished(output: .success(tabs.count))
                return tabs
            } catch let error as TabsListError {
                serviceData.allTabs = .finished(output: .failure(error))
                serviceData.tabsCount = .finished(output: .failure(error))
                throw error
            } catch {
                let wrapped = TabsListError.repositoryFailure(error as NSError)
                serviceData.allTabs = .finished(output: .failure(wrapped))
                serviceData.tabsCount = .finished(output: .failure(wrapped))
                throw wrapped
            }
        case .finished(let output):
            switch output {
            case .success(let tabs):
                return tabs
            case .failure(let error):
                throw error
            }
        case .notStarted, .started:
            throw TabsListError.noAnyTabs
        }
    }

    func resolvedSelectedTabId() async -> CoreBrowser.Tab.ID {
        let fallback = positioning.defaultSelectedTabId
        switch serviceData.selectedTabId {
        case .inProgress(let task):
            do {
                let identifier = try await task.value
                serviceData.selectedTabId = .finished(output: .success(identifier))
                return identifier
            } catch {
                serviceData.selectedTabId = .finished(output: .success(fallback))
                return fallback
            }
        case .finished(let output):
            switch output {
            case .success(let identifier):
                return identifier
            case .failure:
                return fallback
            }
        case .notStarted, .started:
            return fallback
        }
    }

    func waitThenRunMutation<Output>(
        _ work: () async -> Output
    ) async -> Output {
        while case .inProgress(let existing) = mutationLock {
            _ = try? await existing.value
        }
        let gate = MutationLockGate()
        mutationLock = .inProgress(gate.task)
        let result = await work()
        gate.finish()
        mutationLock = .finished(output: .success(()))
        return result
    }

    func subscribeForTabsCountChange() {
        /// This method can't be async, have to use new Task.
        /// ! Forgot to explain why it can't be async!! everything in it requires it, but I'm guessing the AsyncStream
        /// doesn't like it somehow.
        ///
        /// This unstructured task will use data service actor instead of global or main actors.
        Task {
            for await newTabsCount in tabsCountStream {
                for observer in self.tabObservers {
                    await observer.updateTabsCount(with: newTabsCount)
                }
            }
        }
    }

    func subscribeForSelectedTabIdChange() {
        /// This method can't be async - it blocks init,  so have to use new task to avoid this.
        let defaultValue = positioning.defaultSelectedTabId
        Task {
            let filteredId = selectedTabIdStream.drop(while: { identifier in
                return identifier == defaultValue
            })

            for await newSelectedTabId in filteredId {
                guard let tabTuple = tabs.element(by: newSelectedTabId) else {
                    continue
                }
                for observer in tabObservers {
                    await observer.tabDidSelect(
                        tabTuple.index,
                        tabTuple.tab.contentType,
                        tabTuple.tab.id
                    )
                }
            }
        }
    }
}

// MARK: - Array extension

fileprivate extension Array where Element == CoreBrowser.Tab {
    func element(by id: Tab.ID) -> (tab: CoreBrowser.Tab, index: Int)? {
        for (ix, tab) in self.enumerated() where tab.id == id {
            return (tab, ix)
        }
        return nil
    }
}

// MARK: - AddedTabPosition extension

private extension AddedTabPosition {
    func addTab(
        _ tab: CoreBrowser.Tab,
        to tabs: inout [CoreBrowser.Tab],
        _ currentlySelectedId: UUID
    ) -> Int {
        let newIndex: Int
        switch self {
        case .listEnd:
            tabs.append(tab)
            newIndex = tabs.endIndex - 1
        case .afterSelected:
            guard let tabTuple = tabs.element(by: currentlySelectedId) else {
                /// no previously selected tab, probably when reset to one tab happend
                tabs.append(tab)
                return tabs.endIndex - 1
            }
            newIndex = tabTuple.index + 1
            tabs.insert(tab, at: newIndex)
        }
        return newIndex
    }
}

/// Observer notification about an added tab, delivered after `interval`.
private struct DelayedTabAddedNotification {
    let tab: CoreBrowser.Tab
    let select: Bool
    let interval: DispatchTimeInterval
}

/// Signals completion of one mutation so waiters can start the next.
private final class MutationLockGate: @unchecked Sendable {
    let task: InProgressTask<Void, TabsListError>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        self.continuation = continuation
        self.task = InProgressTask {
            for await _ in stream {
                break
            }
        }
    }

    func finish() {
        continuation.yield(())
        continuation.finish()
    }
}

/// App start initial tabs data, this value type
/// is very usseful because it allows to
/// fetch tabs & default content in parallel
struct TabsAppStartInfo {
    /// tabs array
    var tabs: [Tab]
    /// default tab content
    let defaultContentType: Tab.ContentType

    init(
        _ tabs: [Tab],
        _ defaultContentType: Tab.ContentType
    ) {
        self.tabs = tabs
        self.defaultContentType = defaultContentType
    }
}

// MARK: - Dependency

extension DataServiceFactory {
    /// Factory method to create tabs data service and hide an actual implementation
    public static func createTabsService(
        _ tabsRepository: TabsRepository,
        _ positioning: TabsStatesInterface,
        _ tabsSubject: TabsDataSubjectProtocol?,
        _ observingType: ObservingApiType
    ) async -> any TabsDataServiceProtocol {
        await TabsDataService(
            tabsRepository,
            positioning,
            tabsSubject,
            observingType
        )
    }
}
