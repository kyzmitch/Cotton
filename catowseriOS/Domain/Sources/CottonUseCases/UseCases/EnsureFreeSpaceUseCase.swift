//
//  EnsureFreeSpaceUseCase.swift
//  CottonUseCases
//

import AutoMockable
import CottonNetworking
import CottonLogs

public protocol EnsureFreeSpaceUseCase: AutoMockable, Sendable {
  func execute(requiredBytes: Int64?) throws
}

public final class EnsureFreeSpaceUseCaseImpl: EnsureFreeSpaceUseCase {
  private let diskSpace: DiskSpaceProviding

  public init(diskSpace: DiskSpaceProviding) {
    self.diskSpace = diskSpace
  }

  public func execute(requiredBytes: Int64?) throws {
    let reserve = InsufficientSpaceError.reserveBytes
    let mediaBytes = requiredBytes ?? 0
    let totalRequired = mediaBytes + reserve

    switch diskSpace.availableCapacityBytes() {
    case .unknown:
      CottonLogger.downloads.warning("skipping free-space pre-check because capacity is unknown")
      return
    case .known(let available):
      guard available >= totalRequired else {
        throw DownloadError.insufficientSpace(
          InsufficientSpaceError(
            requiredBytes: mediaBytes == 0 ? reserve : mediaBytes,
            availableBytes: available,
            reserveBytes: reserve
          )
        )
      }
    }
  }
}