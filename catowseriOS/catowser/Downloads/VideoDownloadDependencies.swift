//
//  VideoDownloadDependencies.swift
//  catowser
//

import CoreBrowser
import CottonNetworking
import CottonUseCases

@MainActor
enum VideoDownloadDependencies {
  static let contextProvider = WebViewDownloadContextProvider()
  static let diskSpaceProvider = VolumeDiskSpaceProvider()
  static let ensureFreeSpace: EnsureFreeSpaceUseCase = EnsureFreeSpaceUseCaseImpl(
    diskSpace: diskSpaceProvider
  )
  static let downloadUseCase: DownloadVideoSourceUseCase = DownloadVideoSourceUseCaseImpl(
    ensureFreeSpace: ensureFreeSpace
  )
  static let downloadSession: DownloadSessioning = DefaultDownloadSession()
}