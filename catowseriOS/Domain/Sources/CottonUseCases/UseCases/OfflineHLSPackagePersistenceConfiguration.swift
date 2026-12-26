//
//  OfflineHLSPackagePersistenceConfiguration.swift
//  CottonUseCases
//

import Foundation

public struct OfflineHLSPackagePersistenceConfiguration {
  public let homeDirectory: String
  public let fileManager: FileManager

  public init(homeDirectory: String = NSHomeDirectory(), fileManager: FileManager = .default) {
    self.homeDirectory = homeDirectory
    self.fileManager = fileManager
  }
}
