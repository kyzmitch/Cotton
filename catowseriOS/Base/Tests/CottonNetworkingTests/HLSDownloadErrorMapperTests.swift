import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct HLSDownloadErrorMapperTests {
  @Test func mapsHTTP403WithRefererHint() {
    let mapped = HLSDownloadErrorMapper.mapHTTPStatus(403, message: "Forbidden")
    guard case .networkError(let message) = mapped else {
      Issue.record("expected networkError, got \(mapped)")
      return
    }
    #expect(message.contains("403") || message.localizedCaseInsensitiveContains("forbidden"))
    #expect(message.contains(HLSDownloadMessages.failureRefererHint))
  }

  @Test func passesThroughOtherHTTPStatuses() {
  #expect(HLSDownloadErrorMapper.mapHTTPStatus(404, message: "missing") == .httpStatus(404))
  }

  @Test func enrichesDownloadErrorHTTP403() {
    let mapped = HLSDownloadErrorMapper.mapDownloadFailure(DownloadError.httpStatus(403))
    guard case .networkError(let message) = mapped else {
      Issue.record("expected networkError")
      return
    }
    #expect(message.contains(HLSDownloadMessages.failureRefererHint))
  }

  @Test func peakFactorIsOne() {
    #expect(HLSDiskUsePolicy.peakFactor == 1.0)
  }
}
