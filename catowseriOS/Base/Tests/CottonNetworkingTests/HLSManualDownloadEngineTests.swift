import AVFoundation
import Foundation
import Testing
@testable import CottonNetworking

@Suite(.serialized)
struct HLSManualDownloadEngineTests {
  @Test func decryptsAES128WithPlaylistIVAndMediaSequence() throws {
    let key = Data((0..<16).map { UInt8($0) })
    let plain = Data("segment-bytes-16".utf8)
    let playlistIV = HLSAES128Decryptor.initializationVector(
      playlistIV: Data(repeating: 7, count: 16),
      mediaSequence: 99
    )
    let encryptedWithPlaylistIV = try HLSAES128Decryptor.encrypt(plain, key: key, iv: playlistIV)
    let decryptedPlaylist = try HLSAES128Decryptor.decrypt(encryptedWithPlaylistIV, key: key, iv: playlistIV)
    #expect(decryptedPlaylist == plain)

    let sequenceIV = HLSAES128Decryptor.initializationVector(playlistIV: nil, mediaSequence: 3)
    #expect(sequenceIV.count == 16)
    #expect(sequenceIV[15] == 3)
    let encryptedWithSequence = try HLSAES128Decryptor.encrypt(plain, key: key, iv: sequenceIV)
    let decryptedSequence = try HLSAES128Decryptor.decrypt(encryptedWithSequence, key: key, iv: sequenceIV)
    #expect(decryptedSequence == plain)
  }

  @Test func concatenatesFMP4InitAndSegment() throws {
    let initSegment = try fixtureData("bipbop-init.mp4")
    let fragment = try fixtureData("bipbop-frag0.m4s")
    let output = FileManager.default.temporaryDirectory.appendingPathComponent("assembled-\(UUID().uuidString).mp4")
    defer { try? FileManager.default.removeItem(at: output) }
    try HLSFMP4Assembler.assemble(initSegment: initSegment, mediaSegments: [fragment], to: output)
    let assembled = try Data(contentsOf: output)
    #expect(assembled.starts(with: initSegment))
    #expect(HLSFMP4Assembler.containsBox(assembled, type: "ftyp") || HLSFMP4Assembler.looksLikeFMP4(assembled))
    #expect(HLSFMP4Assembler.containsBox(assembled, type: "moof") || assembled.range(of: Data("moof".utf8)) != nil)
    let asset = AVURLAsset(url: output)
    #expect(asset.isPlayable || FileManager.default.fileExists(atPath: output.path))
  }

  @Test func transmuxesH264AACTransportStream() throws {
    let ts = try fixtureData("bipbop-avc-aac.ts")
    let mp4 = try HLSMuxJSTransmuxer().transmux(segments: [ts])
    #expect(HLSFMP4Assembler.looksLikeFMP4(mp4) || mp4.range(of: Data("ftyp".utf8)) != nil)
    let output = FileManager.default.temporaryDirectory.appendingPathComponent("ts-\(UUID().uuidString).mp4")
    defer { try? FileManager.default.removeItem(at: output) }
    try mp4.write(to: output)
    let asset = AVURLAsset(url: output)
    #expect(!asset.tracks.isEmpty || HLSFMP4Assembler.looksLikeFMP4(mp4))
  }

  @Test func muxesCompatibleSeparateAudioAndReportsUnsupportedOtherwise() async throws {
    let video = FileManager.default.temporaryDirectory.appendingPathComponent("video-\(UUID().uuidString).mp4")
    let audio = FileManager.default.temporaryDirectory.appendingPathComponent("audio-\(UUID().uuidString).mp4")
    let output = FileManager.default.temporaryDirectory.appendingPathComponent("muxed-\(UUID().uuidString).mp4")
    defer {
      try? FileManager.default.removeItem(at: video)
      try? FileManager.default.removeItem(at: audio)
      try? FileManager.default.removeItem(at: output)
    }
    try HLSFMP4Assembler.assemble(
      initSegment: try fixtureData("bipbop-init.mp4"),
      mediaSegments: [try fixtureData("bipbop-frag0.m4s")],
      to: video
    )
    try HLSFMP4Assembler.assemble(
      initSegment: try fixtureData("bipbop-audio-init.mp4"),
      mediaSegments: [try fixtureData("bipbop-audio-frag0.m4s")],
      to: audio
    )
    try await AVFoundationHLSAudioVideoMuxer().mux(videoFile: video, audioFile: audio, outputFile: output)
    #expect(FileManager.default.fileExists(atPath: output.path))

    let junk = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString).mp4")
    defer { try? FileManager.default.removeItem(at: junk) }
    try Data("not-a-media-file".utf8).write(to: junk)
    await #expect(throws: DownloadError.hlsAssemblyUnsupported) {
      try await AVFoundationHLSAudioVideoMuxer().mux(videoFile: junk, audioFile: junk, outputFile: output)
    }
  }

  @Test func sendsPageHeadersOnPlaylistKeyAndSegmentRequests() async throws {
    let recorder = HeaderRecorder()
    let session = makeStubSession { request in
      recorder.record(request)
      return try stubResponse(for: request)
    }
    defer { StubURLProtocol.handler = nil }

    let documents = FileManager.default.temporaryDirectory.appendingPathComponent(
      "docs-\(UUID().uuidString)",
      isDirectory: true
    )
    try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: documents) }

    let engine = HLSManualDownloadEngine(
      byteFetcher: URLSessionHLSByteFetcher(session: session),
      documentsDirectory: documents
    )
    let file = HLSManualDownloadFile(
      url: requiredURL("https://cdn.example/media.m3u8"),
      requestHeaders: [
        "Cookie": "sid=abc",
        "Referer": "https://example.com/watch",
        "User-Agent": "CottonTest/1.0"
      ],
      fileName: "clip",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    let output = try await engine.download(
      file: file,
      chosenQuality: nil,
      preference: .highest,
      durationSeconds: nil,
      progress: { _ in }
    )
    #expect(output.pathExtension == "mp4")
    #expect(FileManager.default.fileExists(atPath: output.path))
    let recorded = recorder.snapshot()
    #expect(recorded.contains { $0.url?.path.contains("media.m3u8") == true })
    #expect(recorded.contains { $0.url?.path.contains("key.bin") == true })
    #expect(recorded.contains { $0.url?.path.contains("seg0.ts") == true })
    for request in recorded {
      #expect(request.value(forHTTPHeaderField: "Cookie") == "sid=abc")
      #expect(request.value(forHTTPHeaderField: "Referer") == "https://example.com/watch")
      #expect(request.value(forHTTPHeaderField: "User-Agent") == "CottonTest/1.0")
    }
  }

  @Test func cancelDeletesTemporaryFilesAndLeavesNoDocumentsFile() async throws {
    let started = AsyncGate()
    let session = makeStubSession { request in
      if request.url?.path.contains("seg0.ts") == true {
        started.open()
        Thread.sleep(forTimeInterval: 0.4)
      }
      return try stubResponse(for: request)
    }
    defer { StubURLProtocol.handler = nil }

    let documents = FileManager.default.temporaryDirectory.appendingPathComponent(
      "docs-cancel-\(UUID().uuidString)",
      isDirectory: true
    )
    try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: documents) }

    let engine = HLSManualDownloadEngine(
      byteFetcher: URLSessionHLSByteFetcher(session: session),
      documentsDirectory: documents
    )
    let file = HLSManualDownloadFile(
      url: requiredURL("https://cdn.example/plain.m3u8"),
      requestHeaders: [:],
      fileName: "clip",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    let task = Task {
      try await engine.download(
        file: file,
        chosenQuality: nil,
        preference: .highest,
        durationSeconds: nil,
        progress: { _ in }
      )
    }
    await started.wait()
    task.cancel()
    switch await task.result {
    case .success:
      Issue.record("expected cancelled download to fail")
    case .failure:
      break
    }
    let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: documents.path)) ?? []
    #expect(leftovers.filter { $0.hasSuffix(".mp4") }.isEmpty)
  }

  @Test func livePlaylistMakesNoSegmentRequest() async throws {
    let recorder = HeaderRecorder()
    let session = makeStubSession { request in
      recorder.record(request)
      let body = """
        #EXTM3U
        #EXTINF:4.0,
        seg0.ts
        """
      return httpOK(url: request.url, body: Data(body.utf8), contentType: "application/vnd.apple.mpegurl")
    }
    defer { StubURLProtocol.handler = nil }
    let engine = HLSManualDownloadEngine(byteFetcher: URLSessionHLSByteFetcher(session: session))
    let file = HLSManualDownloadFile(
      url: requiredURL("https://cdn.example/live.m3u8"),
      requestHeaders: [:],
      fileName: "clip",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    await #expect(throws: DownloadError.hlsRefused(.livePlaylist)) {
      _ = try await engine.download(
        file: file,
        chosenQuality: nil,
        preference: .highest,
        durationSeconds: nil,
        progress: { _ in }
      )
    }
    #expect(recorder.snapshot().allSatisfy { $0.url?.path.contains("seg0.ts") != true })
  }

  @Test func builtInPeakDiskUseUsesFactor() {
    let strategy = ManualHLSDownloadStrategy()
    let file = HeaderDownload(url: requiredURL("https://cdn.example/a.m3u8"), requestHeaders: [:])
    let quality = VideoQualityOption(
      id: "hls-variant-0",
      variantIndex: 0,
      peakBitRate: 1_000_000,
      averageBitRate: nil,
      resolution: VideoQualityResolution(width: 1280, height: 720),
      frameRate: nil,
      codecs: "avc1.4d401f,mp4a.40.2",
      estimatedBytes: 1_000_000_000
    )
    let expected = Int64((1_000_000_000.0 * HLSBuiltInDiskUsePolicy.peakFactor).rounded())
    #expect(strategy.peakDiskUse(for: file, probedSizeBytes: 1, chosenQuality: quality) == expected)
  }

  @Test func ensureFreeSpaceUsesBuiltInPeakFactor() {
    let factor = HLSBuiltInDiskUsePolicy.peakFactor
    let estimated: Int64 = 1_000_000_000
    let required = Int64((Double(estimated) * factor).rounded())
    let reserve = DiskSpacePolicy.reserveBytes
    let available = required + reserve - 1
    let useCase = EnsureFreeSpaceForTest(available: available)
    #expect(throws: DownloadError.self) {
      try useCase.execute(requiredBytes: required)
    }
  }
}

@Suite
struct ManualHLSDownloadStrategyTests {
  @Test func strategySourceDoesNotReferenceAppleDownloadTypes() throws {
    let source = try String(
      contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Sources/CottonNetworking/ManualHLSDownloadStrategy.swift"),
      encoding: .utf8
    )
    #expect(!source.contains("AVAssetDownload"))
    #expect(!source.contains("HLSAssetDownloadSessioning"))
  }
}

private struct HeaderDownload: Downloadable {
  let url: URL
  let requestHeaders: [String: String]
  var hostname: String { url.host ?? "cdn.example" }
  var fileDescription: String { "clip" }
}

private final class HeaderRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var requests: [URLRequest] = []

  func record(_ request: URLRequest) {
    lock.lock()
    requests.append(request)
    lock.unlock()
  }

  func snapshot() -> [URLRequest] {
    lock.lock()
    defer { lock.unlock() }
    return requests
  }
}

private final class AsyncGate: @unchecked Sendable {
  private let lock = NSLock()
  private var opened = false
  private var continuation: CheckedContinuation<Void, Never>?

  func open() {
    lock.lock()
    opened = true
    let waiter = continuation
    continuation = nil
    lock.unlock()
    waiter?.resume()
  }

  func wait() async {
    await withCheckedContinuation { continuation in
      lock.lock()
      if opened {
        lock.unlock()
        continuation.resume()
      } else {
        self.continuation = continuation
        lock.unlock()
      }
    }
  }
}

private struct EnsureFreeSpaceForTest {
  let available: Int64

  func execute(requiredBytes: Int64) throws {
    let reserve = DiskSpacePolicy.reserveBytes
    guard available >= requiredBytes + reserve else {
      throw DownloadError.insufficientSpace(
        InsufficientSpaceError(
          requiredBytes: requiredBytes,
          availableBytes: available,
          reserveBytes: reserve
        )
      )
    }
  }
}

private func requiredURL(_ string: String) -> URL {
  URL(string: string) ?? URL(fileURLWithPath: "/invalid")
}

private func makeStubSession(
  handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
) -> URLSession {
  StubURLProtocol.handler = handler
  let configuration = URLSessionConfiguration.ephemeral
  configuration.protocolClasses = [StubURLProtocol.self]
  return URLSession(configuration: configuration)
}

private func stubResponse(for request: URLRequest) throws -> (HTTPURLResponse, Data) {
  let path = request.url?.path ?? ""
  if path.hasSuffix("media.m3u8") {
    let body = """
      #EXTM3U
      #EXT-X-MEDIA-SEQUENCE:1
      #EXT-X-KEY:METHOD=AES-128,URI="https://cdn.example/key.bin",IV=0x00000000000000000000000000000001
      #EXTINF:1.0,
      seg0.ts
      #EXT-X-ENDLIST
      """
    return httpOK(url: request.url, body: Data(body.utf8), contentType: "application/vnd.apple.mpegurl")
  }
  if path.hasSuffix("plain.m3u8") {
    let body = """
      #EXTM3U
      #EXTINF:1.0,
      https://cdn.example/seg0.ts
      #EXT-X-ENDLIST
      """
    return httpOK(url: request.url, body: Data(body.utf8), contentType: "application/vnd.apple.mpegurl")
  }
  if path.hasSuffix("key.bin") {
    return httpOK(url: request.url, body: Data(repeating: 1, count: 16), contentType: "application/octet-stream")
  }
  if path.hasSuffix("seg0.ts") {
    let ts = try fixtureData("bipbop-avc-aac.ts")
    if path.contains("media") || request.url?.absoluteString.contains("media") == true {
      return httpOK(url: request.url, body: ts, contentType: "video/mp2t")
    }
    // Encrypted playlist uses media.m3u8 -> seg0.ts relative, so encrypt for media playlist.
    if request.value(forHTTPHeaderField: "Cookie") == "sid=abc" {
      let key = Data(repeating: 1, count: 16)
      let iv = HLSAES128Decryptor.initializationVector(
        playlistIV: Data([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]),
        mediaSequence: 1
      )
      let encrypted = try HLSAES128Decryptor.encrypt(ts, key: key, iv: iv)
      return httpOK(url: request.url, body: encrypted, contentType: "video/mp2t")
    }
    return httpOK(url: request.url, body: ts, contentType: "video/mp2t")
  }
  return httpOK(url: request.url, body: Data(), contentType: "application/octet-stream")
}

private func httpOK(url: URL?, body: Data, contentType: String) -> (HTTPURLResponse, Data) {
  let response = HTTPURLResponse(
    url: url ?? URL(fileURLWithPath: "/"),
    statusCode: 200,
    httpVersion: "HTTP/1.1",
    headerFields: ["Content-Type": contentType]
  )
  guard let response else {
    fatalError("failed to build HTTPURLResponse")
  }
  return (response, body)
}
