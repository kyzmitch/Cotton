//
//  RecordingTabsObserver.swift
//  CottonTabsTests
//

import CoreBrowser
import CottonTabs
import Foundation

@MainActor
final class RecordingTabsObserver: TabsObserver {
    private(set) var initializedTabs: [CoreBrowser.Tab] = []
    private(set) var tabsCountUpdates: [Int] = []
    private(set) var addedTabs: [CoreBrowser.Tab] = []
    private(set) var replacedTabs: [(tab: CoreBrowser.Tab, index: Int)] = []

    func initializeObserver(with tabs: [CoreBrowser.Tab]) async {
        initializedTabs = tabs
    }

    func updateTabsCount(with tabsCount: Int) async {
        tabsCountUpdates.append(tabsCount)
    }

    func tabDidAdd(_ tab: CoreBrowser.Tab, at index: Int) async {
        addedTabs.append(tab)
    }

    func tabDidReplace(_ tab: CoreBrowser.Tab, at index: Int) async {
        replacedTabs.append((tab, index))
    }
}
