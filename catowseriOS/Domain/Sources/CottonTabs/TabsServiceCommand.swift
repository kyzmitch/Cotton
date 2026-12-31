//
//  TabsServiceCommand.swift
//  CottonDataServices
//
//  Created by Andrey Ermoshin on 20.01.2024.
//  Copyright © 2024 Cotton (former Catowser). All rights reserved.
//

import CoreBrowser
import GenericServiceKit
import Foundation

/// Tabs data service commands for the Command design pattern.
/// Each command case can carry the input data.
public enum TabsServiceCommand: GenericDataServiceCommand, Sendable {
    case getTabsCount
    case getSelectedTabId
    case getAllTabs
    case addTab(Tab, select: Bool)
    case closeTab(Tab)
    case closeTabWithId(Tab.ID)
    case closeAll
    case selectTab(Tab)
    /// Persists the given tab in place of the stored tab with the same id
    case updateTab(Tab)
    case replaceContent(Tab.ContentType, expectedSiteTabID: Tab.ID? = nil)
    case updateSelectedTabPreview(Data?, expectedSiteTabID: Tab.ID? = nil)

    /// All enum cases
    public static let allCases: [TabsServiceCommand] = [
        .getTabsCount,
        .getSelectedTabId,
        .getAllTabs,
        .addTab(.blank, select: false),
        .closeTab(.blank),
        .closeTabWithId(.init()),
        .closeAll,
        .selectTab(.blank),
        .updateTab(.blank),
        .replaceContent(.blank),
        .updateSelectedTabPreview(nil)
    ]
}
