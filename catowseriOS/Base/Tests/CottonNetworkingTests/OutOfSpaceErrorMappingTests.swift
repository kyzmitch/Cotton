import AVFoundation
import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct OutOfSpaceErrorMappingTests {
  @Test func mapsCocoaOutOfSpace() {
    let error = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)
    #expect(OutOfSpaceErrorMapping.isOutOfSpace(error))
  }

  @Test func mapsPOSIXNoSpace() {
    let error = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
    #expect(OutOfSpaceErrorMapping.isOutOfSpace(error))
  }

  @Test func mapsAVDiskFull() {
    let error = NSError(domain: AVFoundationErrorDomain, code: AVError.diskFull.rawValue)
    #expect(OutOfSpaceErrorMapping.isOutOfSpace(error))
  }
}