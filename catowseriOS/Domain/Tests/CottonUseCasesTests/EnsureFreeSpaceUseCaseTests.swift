import CottonNetworking
import Testing
@testable import CottonUseCases

@Suite
struct EnsureFreeSpaceUseCaseTests {
  private struct FixedDiskSpace: DiskSpaceProviding {
    let capacity: AvailableDiskSpace
    func availableCapacityBytes() -> AvailableDiskSpace { capacity }
  }

  @Test func plentyOfSpacePasses() throws {
    let useCase = EnsureFreeSpaceUseCaseImpl(
      diskSpace: FixedDiskSpace(capacity: .known(10_000_000_000))
    )
    try useCase.execute(requiredBytes: 1_000)
  }

  @Test func shortByOneByteFails() {
    let reserve = InsufficientSpaceError.reserveBytes
    let useCase = EnsureFreeSpaceUseCaseImpl(
      diskSpace: FixedDiskSpace(capacity: .known(reserve + 100 - 1))
    )
    #expect(throws: DownloadError.self) {
      try useCase.execute(requiredBytes: 100)
    }
  }

  @Test func exactlyEnoughPasses() throws {
    let reserve = InsufficientSpaceError.reserveBytes
    let required: Int64 = 512
    let useCase = EnsureFreeSpaceUseCaseImpl(
      diskSpace: FixedDiskSpace(capacity: .known(required + reserve))
    )
    try useCase.execute(requiredBytes: required)
  }

  @Test func unknownRequirementChecksReserveOnly() throws {
    let reserve = InsufficientSpaceError.reserveBytes
    let useCase = EnsureFreeSpaceUseCaseImpl(
      diskSpace: FixedDiskSpace(capacity: .known(reserve))
    )
    try useCase.execute(requiredBytes: nil)
  }

  @Test func unknownSizeShortfallAsksForDoubleReserve() {
    let reserve = InsufficientSpaceError.reserveBytes
    let available: Int64 = 54_857_600
    let useCase = EnsureFreeSpaceUseCaseImpl(
      diskSpace: FixedDiskSpace(capacity: .known(available))
    )
    do {
      try useCase.execute(requiredBytes: nil)
      Issue.record("expected insufficient space")
    } catch let DownloadError.insufficientSpace(info) {
      #expect(info.requiredBytes == 0)
      #expect(info.availableBytes == available)
      #expect(info.bytesToFree == reserve - available)
    } catch {
      Issue.record("unexpected error \(error)")
    }
  }

  @Test func unknownCapacityProceeds() throws {
    let useCase = EnsureFreeSpaceUseCaseImpl(diskSpace: FixedDiskSpace(capacity: .unknown))
    try useCase.execute(requiredBytes: 9_999_999)
  }
}
