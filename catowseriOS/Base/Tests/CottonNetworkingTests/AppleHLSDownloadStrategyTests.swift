import AVFoundation
import Foundation
@preconcurrency import ReactiveSwift
import Testing
@testable import CottonNetworking

private let vodPlaylistPreflightText = "#EXTM3U\n#EXT-X-ENDLIST\n"
private let vodMediaPlaylistText = """
  #EXTM3U
  #EXTINF:4.0,
  seg0.ts
  #EXT-X-ENDLIST
  """
private let liveMediaPlaylistText = """
  #EXTM3U
  #EXTINF:4.0,
  seg0.ts
  """
private let vodMasterPlaylistText = """
  #EXTM3U
  #EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360
  low.m3u8
  #EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720
  high.m3u8
  """

private func makeVODPreflightChecker() -> HLSPlaylistPreflightChecker {
  HLSPlaylistPreflightChecker(
    playlistFetcher: FixedPlaylistFetcher(playlistText: vodPlaylistPreflightText),
    drmReader: nil
  )
}

private func testURL(_ string: String, file: StaticString = #file, line: UInt = #line) -> URL {
  guard let url = URL(string: string) else {
    fatalError("Invalid test URL: \(string)", file: file, line: line)
  }
  return url
}

@Suite
struct AppleHLSDownloadStrategyTests {
  private struct SampleHLSDownload: Downloadable {
    let url: URL
    var hostname: String { url.host ?? "host" }
    var fileDescription: String { "sample" }
    var requestHeaders: [String: String]
  }

  private final class FakeHLSSession: HLSAssetDownloadSessioning, @unchecked Sendable {
    private let lock = NSLock()
    var prepareCount = 0
    var startCount = 0
    var lastChosenIndex: Int?
    var lastRequest: HLSAssetDownloadRequest?
    var onStart: (@Sendable (Int?) -> Void)?
    var progressFraction: Double = 0.5
    var completionResult: Result<URL, Error> = .success(
      URL(fileURLWithPath: "/tmp/fake.movpkg", isDirectory: true)
    )

    func prepareForDownloads() {
      lock.lock()
      prepareCount += 1
      lock.unlock()
    }

    func waitUntilCleanupIsReady() async {}

    func protectedOfflinePackageRelativePaths() -> Set<String> { [] }

    func startDownload(
      _ request: HLSAssetDownloadRequest,
      chosenVariantIndex: Int?,
      progress: @escaping @Sendable (Progress) -> Void,
      completion: @escaping @Sendable (Result<URL, Error>) -> Void
    ) -> any HLSAssetDownloadCancellable {
      lock.lock()
      startCount += 1
      lastChosenIndex = chosenVariantIndex
      lastRequest = request
      let handler = onStart
      let fraction = progressFraction
      let result = completionResult
      lock.unlock()
      handler?(chosenVariantIndex)
      let reported = Progress(totalUnitCount: 100)
      reported.completedUnitCount = Int64(fraction * 100)
      progress(reported)
      completion(result)
      return FakeCancelToken()
    }
  }

  private final class FakeCancelToken: @unchecked Sendable, HLSAssetDownloadCancellable {
    private let lock = NSLock()
    private var cancelledFlag = false

    var cancelled: Bool {
      lock.lock()
      defer { lock.unlock() }
      return cancelledFlag
    }

    func cancel() {
      lock.lock()
      cancelledFlag = true
      lock.unlock()
    }
  }

  private struct FakeVariantLister: HLSVariantListing {
    let variants: [HLSVariantDescriptor]

    func listVariants(for request: HLSAssetDownloadRequest) async throws -> [HLSVariantDescriptor] {
      _ = request
      return variants
    }
  }

  private final class HangingHLSSession: HLSAssetDownloadSessioning, @unchecked Sendable {
    let token = FakeCancelToken()

    func prepareForDownloads() {}

    func waitUntilCleanupIsReady() async {}

    func protectedOfflinePackageRelativePaths() -> Set<String> { [] }

    func startDownload(
      _ request: HLSAssetDownloadRequest,
      chosenVariantIndex: Int?,
      progress: @escaping @Sendable (Progress) -> Void,
      completion: @escaping @Sendable (Result<URL, Error>) -> Void
    ) -> any HLSAssetDownloadCancellable {
      _ = request
      _ = chosenVariantIndex
      _ = progress
      _ = completion
      return token
    }
  }

  @Test func avURLAssetOptionsIncludeCookieAndUserAgent() {
    let url = testURL("https://cdn.example/vod.m3u8")
    let options = HLSAssetURLRequestContext.avURLAssetOptions(
      url: url,
      requestHeaders: [
        "Cookie": "sid=abc",
        "User-Agent": "CottonTest/1.0"
      ]
    )
    #expect(options[AVURLAssetHTTPUserAgentKey] as? String == "CottonTest/1.0")
    let cookies = options[AVURLAssetHTTPCookiesKey] as? [HTTPCookie]
    #expect(cookies?.count == 1)
    #expect(cookies?.first?.name == "sid")
    #expect(cookies?.first?.value == "abc")
  }

  @Test func variantPickerChoosesHighestResolution() {
    let variants = [
      HLSVariantDescriptor(sourceVariantIndex: 0, presentationWidth: 640, presentationHeight: 360, peakBitRate: 800_000),
      HLSVariantDescriptor(sourceVariantIndex: 1, presentationWidth: 1920, presentationHeight: 1080, peakBitRate: 5_000_000)
    ]
    let index = HLSVariantPicker.chosenIndex(in: variants, preference: .highest)
    #expect(index == 1)
  }

  @Test func refusesWhenInAppSettingOff() async {
    let fakeSession = FakeHLSSession()
    let strategy = AppleHLSDownloadStrategy(
      gating: ClosureHLSInAppPlaybackGating { false },
      downloadSession: fakeSession,
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: makeVODPreflightChecker()
    )
    let file = SampleHLSDownload(
      url: testURL("https://cdn.example/vod.m3u8"),
      requestHeaders: [:]
    )
    let error = await producerFailure(strategy.download(file: file, session: FailingDownloadSession()))
    guard case .hlsInAppPlaybackDisabled = error else {
      Issue.record("expected hlsInAppPlaybackDisabled, got \(error)")
      return
    }
    #expect(fakeSession.startCount == 0)
  }

  @Test func forwardsChosenVariantIndexForHighest() async throws {
    let fakeSession = FakeHLSSession()
    let lister = FakeVariantLister(variants: [
      HLSVariantDescriptor(sourceVariantIndex: 0, presentationWidth: 640, presentationHeight: 360, peakBitRate: 800_000),
      HLSVariantDescriptor(sourceVariantIndex: 1, presentationWidth: 1280, presentationHeight: 720, peakBitRate: 2_500_000)
    ])
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: lister,
      preflightChecker: makeVODPreflightChecker()
    )
    let file = ConfiguredDownload(
      base: SampleHLSDownload(
        url: testURL("https://cdn.example/master.m3u8"),
        requestHeaders: [:]
      ),
      requestHeaders: ["User-Agent": "UA/1", "Cookie": "a=b"],
      hlsVariantPreference: .highest
    )
    let url = try await producerCompleteURL(strategy.download(file: file, session: FailingDownloadSession()))
    #expect(fakeSession.startCount == 1)
    #expect(fakeSession.lastChosenIndex == 1)
    #expect(fakeSession.lastRequest?.requestHeaders["User-Agent"] == "UA/1")
    #expect(url.path.contains("fake.movpkg"))
  }

  @Test func forwardsProgressEvents() async throws {
    let fakeSession = FakeHLSSession()
    fakeSession.progressFraction = 0.42
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: makeVODPreflightChecker()
    )
    let file = SampleHLSDownload(
      url: testURL("https://cdn.example/vod.m3u8"),
      requestHeaders: [:]
    )
    let progressValues = try await producerProgressValues(
      strategy.download(file: file, session: FailingDownloadSession())
    )
    #expect(progressValues.contains { $0.fractionCompleted > 0.4 && $0.fractionCompleted < 0.45 })
  }

  @Test func cancelsActiveDownload() async throws {
    let hangingSession = HangingHLSSession()
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: hangingSession,
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: makeVODPreflightChecker()
    )
    let file = SampleHLSDownload(
      url: testURL("https://cdn.example/vod.m3u8"),
      requestHeaders: [:]
    )
  let disposable = strategy.download(file: file, session: FailingDownloadSession()).start()
    try await Task.sleep(nanoseconds: 100_000_000)
    disposable.dispose()
    #expect(hangingSession.token.cancelled)
  }

  @Test func qualityOptionsComeFromVariantLister() async throws {
    let lister = FakeVariantLister(variants: [
      HLSVariantDescriptor(sourceVariantIndex: 0, presentationWidth: 1280, presentationHeight: 720, peakBitRate: 2_500_000),
      HLSVariantDescriptor(sourceVariantIndex: 1, presentationWidth: 1920, presentationHeight: 1080, peakBitRate: 5_000_000)
    ])
    let strategy = AppleHLSDownloadStrategy(
      variantLister: lister,
      preflightChecker: makeVODPreflightChecker()
    )
    let file = SampleHLSDownload(
      url: testURL("https://cdn.example/master.m3u8"),
      requestHeaders: [:]
    )
    let options = try await strategy.qualityOptions(
      for: file,
      context: VideoQualityListingContext(durationSeconds: 100)
    )
    #expect(options.count == 2)
    #expect(options.first?.resolution?.height == 1080)
  }

  @Test func downloadUsesChosenVideoQualityVariantIndex() async throws {
    let fakeSession = FakeHLSSession()
    let lister = FakeVariantLister(variants: [
      HLSVariantDescriptor(sourceVariantIndex: 0, presentationWidth: 640, presentationHeight: 360, peakBitRate: 800_000),
      HLSVariantDescriptor(sourceVariantIndex: 1, presentationWidth: 1280, presentationHeight: 720, peakBitRate: 2_500_000)
    ])
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: lister,
      preflightChecker: makeVODPreflightChecker()
    )
    let chosen = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 800_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 640, height: 360),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: nil
    )
    let file = ConfiguredDownload(
      base: SampleHLSDownload(url: testURL("https://cdn.example/master.m3u8"), requestHeaders: [:]),
      chosenVideoQuality: chosen
    )
    _ = try await producerCompleteURL(strategy.download(file: file, session: FailingDownloadSession()))
    #expect(fakeSession.lastChosenIndex == 0)
  }

  @Test func preparesSessionOnConstruction() {
    let fakeSession = FakeHLSSession()
    _ = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: makeVODPreflightChecker()
    )
    #expect(fakeSession.prepareCount >= 1)
  }

  @Test func refusesLivePlaylistBeforeVariantListerRuns() async {
    let lister = CountingVariantLister()
    let checker = HLSPlaylistPreflightChecker(
      playlistFetcher: FixedPlaylistFetcher(playlistText: "#EXTM3U\n#EXTINF:1,\nseg.ts\n"),
      drmReader: nil
    )
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: FakeHLSSession(),
      variantLister: lister,
      preflightChecker: checker
    )
    let file = SampleHLSDownload(url: testURL("https://cdn.example/live.m3u8"), requestHeaders: [:])
    await #expect(throws: DownloadError.hlsRefused(.livePlaylist)) {
      _ = try await strategy.qualityOptions(for: file, context: VideoQualityListingContext(durationSeconds: nil))
    }
    #expect(await lister.listCount == 0)
  }

  @Test func qualityOptionsAcceptVODMasterPlaylistWithoutEndList() async throws {
    let lister = FakeVariantLister(variants: [
      HLSVariantDescriptor(sourceVariantIndex: 0, presentationWidth: 640, presentationHeight: 360, peakBitRate: 800_000),
      HLSVariantDescriptor(sourceVariantIndex: 1, presentationWidth: 1280, presentationHeight: 720, peakBitRate: 2_500_000)
    ])
    let checker = HLSPlaylistPreflightChecker(
      playlistFetcher: MappedPlaylistFetcher(playlists: [
        "https://cdn.example/master.m3u8": vodMasterPlaylistText,
        "https://cdn.example/low.m3u8": vodMediaPlaylistText,
        "https://cdn.example/high.m3u8": vodMediaPlaylistText
      ]),
      drmReader: nil
    )
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: FakeHLSSession(),
      variantLister: lister,
      preflightChecker: checker
    )
    let file = SampleHLSDownload(url: testURL("https://cdn.example/master.m3u8"), requestHeaders: [:])
    let options = try await strategy.qualityOptions(
      for: file,
      context: VideoQualityListingContext(durationSeconds: 100)
    )
    #expect(options.count == 2)
    #expect(options.first?.resolution?.height == 720)
  }

  @Test func refusesLiveMasterPlaylistBeforeVariantListerRuns() async {
    let lister = CountingVariantLister()
    let checker = HLSPlaylistPreflightChecker(
      playlistFetcher: MappedPlaylistFetcher(playlists: [
        "https://cdn.example/live-master.m3u8": vodMasterPlaylistText,
        "https://cdn.example/low.m3u8": liveMediaPlaylistText,
        "https://cdn.example/high.m3u8": liveMediaPlaylistText
      ]),
      drmReader: nil
    )
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: FakeHLSSession(),
      variantLister: lister,
      preflightChecker: checker
    )
    let file = SampleHLSDownload(url: testURL("https://cdn.example/live-master.m3u8"), requestHeaders: [:])
    await #expect(throws: DownloadError.hlsRefused(.livePlaylist)) {
      _ = try await strategy.qualityOptions(for: file, context: VideoQualityListingContext(durationSeconds: nil))
    }
    #expect(await lister.listCount == 0)
  }

  @Test func downloadRefusesProtectedFlagWithoutStartingSession() async {
    let fakeSession = FakeHLSSession()
    let checker = HLSPlaylistPreflightChecker(playlistFetcher: FailingPlaylistFetcher(), drmReader: nil)
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: checker
    )
    let file = ProtectedHLSDownload(url: testURL("https://cdn.example/vod.m3u8"))
    let error = await producerFailure(strategy.download(file: file, session: FailingDownloadSession()))
    guard case .hlsRefused(.sourceMarkedProtected) = error else {
      Issue.record("expected sourceMarkedProtected, got \(error)")
      return
    }
    #expect(fakeSession.startCount == 0)
  }

  @Test func mapsDownloaderFailureWithRefererHint() async {
    let fakeSession = FakeHLSSession()
    fakeSession.completionResult = .failure(DownloadError.httpStatus(403))
    let checker = HLSPlaylistPreflightChecker(
      playlistFetcher: FixedPlaylistFetcher(playlistText: "#EXTM3U\n#EXT-X-ENDLIST\n"),
      drmReader: nil
    )
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: checker
    )
    let file = SampleHLSDownload(url: testURL("https://cdn.example/vod.m3u8"), requestHeaders: [:])
    let error = await producerFailure(strategy.download(file: file, session: FailingDownloadSession()))
    guard case .networkError(let message) = error else {
      Issue.record("expected enriched network error, got \(error)")
      return
    }
    #expect(message.contains(HLSDownloadMessages.failureRefererHint))
    #expect(fakeSession.startCount == 1)
  }

  @Test func doesNotPersistPackageOnDownloadFailure() async {
    let fakeSession = FakeHLSSession()
    fakeSession.completionResult = .failure(URLError(.notConnectedToInternet))
    let persister = CountingPackagePersister()
    let checker = HLSPlaylistPreflightChecker(
      playlistFetcher: FixedPlaylistFetcher(playlistText: "#EXTM3U\n#EXT-X-ENDLIST\n"),
      drmReader: nil
    )
    let strategy = AppleHLSDownloadStrategy(
      downloadSession: fakeSession,
      variantLister: FakeVariantLister(variants: []),
      packagePersisting: persister,
      preflightChecker: checker
    )
    let file = SampleHLSDownload(url: testURL("https://cdn.example/vod.m3u8"), requestHeaders: [:])
    _ = await producerFailure(strategy.download(file: file, session: FailingDownloadSession()))
    #expect(persister.finishCount == 0)
  }

  @Test func peakDiskUseUsesEstimatedBytesTimesFactor() {
    let strategy = AppleHLSDownloadStrategy(
      variantLister: FakeVariantLister(variants: []),
      preflightChecker: makeVODPreflightChecker()
    )
    let file = SampleHLSDownload(url: testURL("https://cdn.example/vod.m3u8"), requestHeaders: [:])
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: 50_000
    )
    #expect(
      strategy.peakDiskUse(for: file, probedSizeBytes: 9_999_999, chosenQuality: quality) == 50_000
    )
    #expect(strategy.peakDiskUse(for: file, probedSizeBytes: 9_999_999, chosenQuality: nil) == nil)
    let unknownDurationQuality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 2_500_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: nil,
      estimatedBytes: nil
    )
    #expect(
      strategy.peakDiskUse(for: file, probedSizeBytes: nil, chosenQuality: unknownDurationQuality) == nil
    )
  }
}

private struct FixedPlaylistFetcher: HLSPlaylistTextFetching {
  let playlistText: String
  func fetchPlaylistText(url: URL, requestHeaders: [String: String]) async throws -> String {
    _ = url
    _ = requestHeaders
    return playlistText
  }
}

private struct MappedPlaylistFetcher: HLSPlaylistTextFetching {
  let playlists: [String: String]
  func fetchPlaylistText(url: URL, requestHeaders: [String: String]) async throws -> String {
    _ = requestHeaders
    guard let text = playlists[url.absoluteString] else {
      throw DownloadError.networkError("missing playlist for \(url.absoluteString)")
    }
    return text
  }
}

private struct FailingPlaylistFetcher: HLSPlaylistTextFetching {
  func fetchPlaylistText(url: URL, requestHeaders: [String: String]) async throws -> String {
    _ = url
    _ = requestHeaders
    throw DownloadError.networkError("should not fetch when protected flag is set")
  }
}

private struct ProtectedHLSDownload: Downloadable, HLSProtectionFlagProviding {
  let url: URL
  var hostname: String { url.host ?? "host" }
  var fileDescription: String { "protected" }
  var requestHeaders: [String: String] { [:] }
  var sourceMarkedProtected: Bool { true }
}

private actor CountingVariantLister: HLSVariantListing {
  private(set) var listCount = 0

  func listVariants(for request: HLSAssetDownloadRequest) async throws -> [HLSVariantDescriptor] {
    _ = request
    listCount += 1
    return []
  }
}

private final class CountingPackagePersister: HLSDownloadPackagePersisting, @unchecked Sendable {
  private let lock = NSLock()
  var finishCount = 0

  func finishSuccessfulDownload(packageURL: URL, assetTitle: String) throws -> URL {
    _ = packageURL
    _ = assetTitle
    lock.lock()
    finishCount += 1
    lock.unlock()
    return packageURL
  }

  func removePersistedPackage(packageURL: URL) throws {
    _ = packageURL
  }
}

private struct FailingDownloadSession: DownloadSessioning {
  func download(_ file: Downloadable) -> FileDownloadProducer {
    _ = file
    return FileDownloadProducer { observer, _ in
      observer.send(error: .networkError("unused"))
    }
  }

  func probeResource(at url: URL, headers: [String: String]) -> RemoteFileInfoProducer {
    _ = url
    _ = headers
    return RemoteFileInfoProducer { observer, _ in
      observer.send(error: .networkError("unused"))
    }
  }
}

private func producerFailure(_ producer: FileDownloadProducer) async -> DownloadError {
  await withCheckedContinuation { continuation in
    producer.start { event in
      if case .failed(let error) = event {
        continuation.resume(returning: error)
      }
    }
  }
}

private func producerCompleteURL(_ producer: FileDownloadProducer) async throws -> URL {
  try await withCheckedThrowingContinuation { continuation in
    producer.start { event in
      switch event {
      case .value(.complete(let url)):
        continuation.resume(returning: url)
      case .failed(let error):
        continuation.resume(throwing: error)
      default:
        break
      }
    }
  }
}

private func producerProgressValues(_ producer: FileDownloadProducer) async throws -> [Progress] {
  try await withCheckedThrowingContinuation { continuation in
    var values: [Progress] = []
    producer.start { event in
      switch event {
      case .value(.progress(let progress)):
        values.append(progress)
      case .value(.complete):
        continuation.resume(returning: values)
      case .failed(let error):
        continuation.resume(throwing: error)
      default:
        break
      }
    }
  }
}
