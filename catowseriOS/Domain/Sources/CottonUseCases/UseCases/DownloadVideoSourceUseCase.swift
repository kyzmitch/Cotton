//
//  DownloadVideoSourceUseCase.swift
//  CottonUseCases
//

import AutoMockable
import CottonNetworking
import CottonPlugins
@preconcurrency import ReactiveSwift

public protocol DownloadVideoSourceUseCase: AutoMockable, Sendable {
  func peakDiskUse(for source: DetectedVideoSource, probedSizeBytes: Int?) -> Int64?
  func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning
  ) throws -> FileDownloadProducer
}

public final class DownloadVideoSourceUseCaseImpl: DownloadVideoSourceUseCase {
  private let progressiveStrategy = ProgressiveDownloadStrategy()
  private let appleHLSStrategy: AppleHLSDownloadStrategy
  private let ensureFreeSpace: EnsureFreeSpaceUseCase

  public init(
    ensureFreeSpace: EnsureFreeSpaceUseCase,
    allowHLSInAppPlayback: @escaping @Sendable () -> Bool = { true },
    hlsPackagePersisting: any HLSDownloadPackagePersisting = PassThroughHLSDownloadPackagePersisting()
  ) {
    self.ensureFreeSpace = ensureFreeSpace
    self.appleHLSStrategy = AppleHLSDownloadStrategy(
      gating: ClosureHLSInAppPlaybackGating(allowHLSInAppPlayback),
      packagePersisting: hlsPackagePersisting
    )
  }

  public func peakDiskUse(for source: DetectedVideoSource, probedSizeBytes: Int?) -> Int64? {
    strategy(for: source.kind).peakDiskUse(for: source, probedSizeBytes: probedSizeBytes)
  }

  public func startDownload(
    source: DetectedVideoSource,
    configured: ConfiguredDownload,
    probedSizeBytes: Int?,
    session: DownloadSessioning
  ) throws -> FileDownloadProducer {
    try ensureFreeSpace.execute(requiredBytes: peakDiskUse(for: source, probedSizeBytes: probedSizeBytes))
    guard source.kind != .dash, source.kind != .blob else {
      throw DownloadError.unsupportedVideoKind
    }
    return strategy(for: source.kind).download(file: configured, session: session)
  }

  private func strategy(for kind: DetectedVideoSource.Kind) -> VideoDownloadStrategy {
    switch kind {
    case .progressive:
      return progressiveStrategy
    case .hls:
      return appleHLSStrategy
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
