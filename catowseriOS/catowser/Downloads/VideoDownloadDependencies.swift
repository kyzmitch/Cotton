//
//  VideoDownloadDependencies.swift
//  catowser
//

import CoreBrowser
import CottonNetworking
import CottonUseCases
import CottonPlugins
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
  static let listOfflineHLSPackages: ListOfflineHLSPackagesUseCase =
    ListOfflineHLSPackagesUseCaseImpl(store: offlinePackageStore)

  static func completedOfflineHLSPackages() -> [OfflineHLSPackageRecord] {
    (try? listOfflineHLSPackages.execute()) ?? []
  }

  static func completedOfflinePackageURL(for source: DetectedVideoSource) -> URL? {
    completedOfflineHLSPackages()
      .first { $0.matchesSourceFileName(source.fileName) }?
      .resolvedURL()
  }

  static func hasCompletedOfflineHLSLibrary() -> Bool {
    guard VideoDownloadSnifferEnabled.storedBoolValue() else { return false }
    return !completedOfflineHLSPackages().isEmpty
  }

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
