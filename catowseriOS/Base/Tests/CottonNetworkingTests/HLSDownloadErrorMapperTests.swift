import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct HLSDownloadErrorMapperTests {
  @Test func mapsHTTP403WithRefererHint() {
    let mapped = DownloadError.mappingHTTPStatus(403, message: "Forbidden")
    guard case .networkError(let message) = mapped else {
      Issue.record("expected networkError, got \(mapped)")
      return
    }
    #expect(message.contains("403") || message.localizedCaseInsensitiveContains("forbidden"))
    #expect(message.contains(HLSDownloadRefusal.failureRefererHint))
  }

  @Test func passesThroughOtherHTTPStatuses() {
  #expect(DownloadError.mappingHTTPStatus(404, message: "missing") == .httpStatus(404))
  }

  @Test func enrichesDownloadErrorHTTP403() {
    let mapped = DownloadError.mappingDownloadFailure(DownloadError.httpStatus(403))
    guard case .networkError(let message) = mapped else {
      Issue.record("expected networkError")
      return
    }
    #expect(message.contains(HLSDownloadRefusal.failureRefererHint))
  }

  @available(macOS 13, iOS 16, *)
  @Test func peakFactorIsOne() {
    #expect(AppleHLSDownloadStrategy.peakDiskUseFactor == 1.0)
  }
}
