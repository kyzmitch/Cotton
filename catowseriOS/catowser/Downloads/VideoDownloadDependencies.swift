//
//  VideoDownloadDependencies.swift
//  catowser
//

import CoreBrowser
import CottonNetworking
import CottonUseCases
import FeatureFlags
import Foundation

@MainActor
struct VideoDownloadDependencies {
  private static let offlinePackageStore: OfflineHLSPackageStoring = {
    let fileURL = (try? JSONOfflineHLSPackageStore.defaultFileURL()) ?? URL(
      fileURLWithPath: NSTemporaryDirectory()
    ).appendingPathComponent("cotton-offline-hls-packages.json")
    return JSONOfflineHLSPackageStore(fileURL: fileURL)
  }()

  static let contextProvider = WebViewDownloadContextProvider()
  static let diskSpaceProvider = VolumeDiskSpaceProvider()
  static let ensureFreeSpace: EnsureFreeSpaceUseCase = EnsureFreeSpaceUseCaseImpl(
    diskSpace: diskSpaceProvider
  )
  static let saveOfflineHLSPackage: SaveOfflineHLSPackageUseCase = SaveOfflineHLSPackageUseCaseImpl(
    store: offlinePackageStore
  )
  static let deleteOfflineHLSPackage: DeleteOfflineHLSPackageUseCase = DeleteOfflineHLSPackageUseCaseImpl(
    store: offlinePackageStore
  )
  static let reconcileOfflineHLSPackages: ReconcileOfflineHLSPackagesUseCase =
    ReconcileOfflineHLSPackagesUseCaseImpl(store: offlinePackageStore)

  private static let hlsPackagePersisting: HLSDownloadPackagePersisting = HLSDownloadPackagePersistingAdapter(
    save: saveOfflineHLSPackage,
    delete: deleteOfflineHLSPackage
  )

  static let downloadUseCase: DownloadVideoSourceUseCase = DownloadVideoSourceUseCaseImpl(
    ensureFreeSpace: ensureFreeSpace,
    allowHLSInAppPlayback: { AllowHLSInAppPlayback.storedBoolValue() },
    hlsPackagePersisting: hlsPackagePersisting,
    hlsEngine: { HLSDownloadEngine.storedValue() }
  )
  static let downloadSession: DownloadSessioning = DefaultDownloadSession()

  static func prepareOfflineHLSPackagesOnLaunch() {
    Task {
      await AVFoundationHLSAssetDownloadSession.shared.waitUntilCleanupIsReady()
      let protected = AVFoundationHLSAssetDownloadSession.shared.protectedOfflinePackageRelativePaths()
      _ = try? reconcileOfflineHLSPackages.execute(protectedRelativePaths: protected)
    }
  }
}
