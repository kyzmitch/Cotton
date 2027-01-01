//
//  TabsDataServiceProtocol+Reads.swift
//  CottonUseCases
//

import CoreBrowser
import CottonTabs

extension TabsDataServiceProtocol {
    func readAllTabs() async throws -> [CoreBrowser.Tab] {
        let serviceData = await sendCommand(.getAllTabs, nil)
        guard case let .finished(result) = serviceData.allTabs else {
            throw AppError.commandNotFinishedYet
        }
        return try result.get()
    }

    func readSelectedTabId() async throws -> CoreBrowser.Tab.ID {
        let serviceData = await sendCommand(.getSelectedTabId, nil)
        guard case let .finished(result) = serviceData.selectedTabId else {
            throw AppError.commandNotFinishedYet
        }
        return try result.get()
    }
}
