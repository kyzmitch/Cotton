//
//  VideoDownloadDependencies.swift
//  catowser
//

import CoreBrowser
import CottonNetworking
import CottonUseCases
import FeatureFlags

@MainActor
enum VideoDownloadDependencies {
  static let contextProvider = WebViewDownloadContextProvider()
  static let diskSpaceProvider = VolumeDiskSpaceProvider()
  static let ensureFreeSpace: EnsureFreeSpaceUseCase = EnsureFreeSpaceUseCaseImpl(
    diskSpace: diskSpaceProvider
  )
  static let downloadUseCase: DownloadVideoSourceUseCase = DownloadVideoSourceUseCaseImpl(
    ensureFreeSpace: ensureFreeSpace,
    allowHLSInAppPlayback: { AllowHLSInAppPlayback.storedBoolValue() }
  )
  static let downloadSession: DownloadSessioning = DefaultDownloadSession()
}