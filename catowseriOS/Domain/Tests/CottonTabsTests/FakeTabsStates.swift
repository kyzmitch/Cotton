//
//  FakeTabsStates.swift
//  CottonTabsTests
//

import CoreBrowser
import CottonTabs

struct FakeTabsStates: TabsStatesInterface {
    var addPosition: AddedTabPosition { get async { .listEnd } }
    var contentState: Tab.ContentType { get async { .blank } }
    let addSpeed: TabAddSpeed
    let defaultSelectedTabId: Tab.ID

    init(
        defaultSelectedTabId: Tab.ID = Tab.ID(),
        addSpeed: TabAddSpeed = .immediately
    ) {
        self.defaultSelectedTabId = defaultSelectedTabId
        self.addSpeed = addSpeed
    }
}
