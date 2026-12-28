//
//  DownloadVideoSourceUseCase.swift
//  CottonUseCases
//

import AutoMockable
import CoreBrowser
import CottonNetworking
import CottonPlugins
@preconcurrency import ReactiveSwift

public protocol DownloadVideoSourceUseCase: AutoMockable, Sendable {
  func qualityOptions(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    durationSeconds: Double?
  ) async throws -> [VideoQualityOption]
  func peakDiskUse(for source: DetectedVideoSource, probedSizeBytes: Int?) -> Int64?
  func peakDiskUse(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?
  ) -> Int64?
  func peakDiskUse(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    hlsEngine: HLSDownloadEngine
  ) -> Int64?
  func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning
  ) throws -> FileDownloadProducer
  func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning,
    hlsEngine: HLSDownloadEngine
  ) throws -> FileDownloadProducer
}

public extension DownloadVideoSourceUseCase {
  func peakDiskUse(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    hlsEngine: HLSDownloadEngine
  ) -> Int64? {
    _ = hlsEngine
    return peakDiskUse(for: source, configured: configured, probedSizeBytes: probedSizeBytes)
  }

  func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning,
    hlsEngine: HLSDownloadEngine
  ) throws -> FileDownloadProducer {
    _ = hlsEngine
    return try startDownload(
      source: source,
      configured: configured,
      probedSizeBytes: probedSizeBytes,
      session: session
    )
  }
}

/// Registers progressive vs HLS download strategies (Decision 16 strategy-B seam).
public final class DownloadVideoSourceUseCaseImpl: DownloadVideoSourceUseCase {
  private let progressiveStrategy = ProgressiveDownloadStrategy()
  private let appleHLSStrategy: AppleHLSDownloadStrategy
  private let manualHLSStrategy: ManualHLSDownloadStrategy
  private let ensureFreeSpace: EnsureFreeSpaceUseCase
  private let hlsEngine: @Sendable () -> HLSDownloadEngine

  public init(
    ensureFreeSpace: EnsureFreeSpaceUseCase,
    allowHLSInAppPlayback: @escaping @Sendable () -> Bool = { true },
    hlsPackagePersisting: any HLSDownloadPackagePersisting = PassThroughHLSDownloadPackagePersisting(),
    hlsEngine: @escaping @Sendable () -> HLSDownloadEngine = { .apple },
    manualHLSStrategy: ManualHLSDownloadStrategy = ManualHLSDownloadStrategy()
  ) {
    self.ensureFreeSpace = ensureFreeSpace
    self.hlsEngine = hlsEngine
    self.manualHLSStrategy = manualHLSStrategy
    self.appleHLSStrategy = AppleHLSDownloadStrategy(
      gating: ClosureHLSInAppPlaybackGating(allowHLSInAppPlayback),
      packagePersisting: hlsPackagePersisting
    )
  }

  public func qualityOptions(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    durationSeconds: Double?
  ) async throws -> [VideoQualityOption] {
    let context = VideoQualityListingContext(
      requestHeaders: configured.requestHeaders,
      durationSeconds: durationSeconds ?? configured.qualityListingDurationSeconds
    )
    return try await strategy(for: source.kind, engine: hlsEngine()).qualityOptions(
      for: configured,
      context: context
    )
  }

  public func peakDiskUse(for source: DetectedVideoSource, probedSizeBytes: Int?) -> Int64? {
    peakDiskUse(for: source, configured: ConfiguredDownload(base: source), probedSizeBytes: probedSizeBytes)
  }

  public func peakDiskUse(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?
  ) -> Int64? {
    peakDiskUse(
      for: source,
      configured: configured,
      probedSizeBytes: probedSizeBytes,
      hlsEngine: hlsEngine()
    )
  }

  public func peakDiskUse(
    for source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    hlsEngine: HLSDownloadEngine
  ) -> Int64? {
    strategy(for: source.kind, engine: hlsEngine).peakDiskUse(
      for: configured,
      probedSizeBytes: probedSizeBytes,
      chosenQuality: configured.chosenVideoQuality
    )
  }

  public func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning
  ) throws -> FileDownloadProducer {
    try startDownload(
      source: source,
      configured: configured,
      probedSizeBytes: probedSizeBytes,
      session: session,
      hlsEngine: hlsEngine()
    )
  }

  public func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning,
    hlsEngine: HLSDownloadEngine
  ) throws -> FileDownloadProducer {
    try ensureFreeSpace.execute(
      requiredBytes: peakDiskUse(
        for: source,
        configured: configured,
        probedSizeBytes: probedSizeBytes,
        hlsEngine: hlsEngine
      )
    )
    guard source.kind != .dash, source.kind != .blob else {
      throw DownloadError.unsupportedVideoKind
    }
    return strategy(for: source.kind, engine: hlsEngine).download(file: configured, session: session)
  }

  private func strategy(for kind: DetectedVideoSource.Kind, engine: HLSDownloadEngine) -> VideoDownloadStrategy {
    switch kind {
    case .progressive:
      return progressiveStrategy
    case .hls:
      switch engine {
      case .apple:
        return appleHLSStrategy
      case .builtIn:
        return manualHLSStrategy
      }
    case .dash, .blob:
      return UnsupportedVideoDownloadStrategy()
    }
  }
}

private struct UnsupportedVideoDownloadStrategy: VideoDownloadStrategy {
  func download(file: Downloadable, session: DownloadSessioning) -> FileDownloadProducer {
    _ = file
    _ = session
    return FileDownloadProducer { observer, _ in
      observer.send(error: .unsupportedVideoKind)
    }
  }
}
