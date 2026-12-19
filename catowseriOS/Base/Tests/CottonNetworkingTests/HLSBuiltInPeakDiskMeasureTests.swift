import Foundation
import Testing
@testable import CottonNetworking

@Suite(.serialized)
struct HLSBuiltInPeakDiskMeasureTests {
  @Test func measurePeakDiskUseOnKnownStream() async throws {
    guard ProcessInfo.processInfo.environment["MEASURE_HLS_PEAK"] == "1" else {
      return
    }
    let documents = FileManager.default.temporaryDirectory
      .appendingPathComponent("peak-docs-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: documents) }

    let sampler = PeakDiskSampler(documentsDirectory: documents)
    sampler.start()
    let engine = HLSManualDownloadEngine(documentsDirectory: documents)
    let file = HLSManualDownloadFile(
      url: URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/v2/prog_index.m3u8")
        ?? URL(fileURLWithPath: "/"),
      requestHeaders: [
        "Referer": "https://developer.apple.com/",
        "User-Agent": "CottonPeakMeasure/1.0"
      ],
      fileName: "bipbop-v2",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    let output = try await engine.download(
      file: file,
      chosenQuality: nil,
      preference: .highest,
      durationSeconds: nil,
      progress: { _ in sampler.sample() }
    )
    sampler.sample()
    let assembled = (try FileManager.default.attributesOfItem(atPath: output.path)[.size] as? NSNumber)?.int64Value ?? 0
    let peak = sampler.peakBytes
    let ratio = assembled > 0 ? Double(peak) / Double(assembled) : 0
    print("HLS_PEAK_MEASURE assembled=\(assembled) peak=\(peak) ratio=\(ratio)")
    #expect(assembled > 0)
    #expect(peak >= assembled)

    let audioDocuments = FileManager.default.temporaryDirectory
      .appendingPathComponent("peak-audio-docs-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: audioDocuments, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: audioDocuments) }
    let audioSampler = PeakDiskSampler(documentsDirectory: audioDocuments)
    audioSampler.start()
    let audioEngine = HLSManualDownloadEngine(documentsDirectory: audioDocuments)
    let audioFile = HLSManualDownloadFile(
      url: URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/v2/prog_index.m3u8")
        ?? URL(fileURLWithPath: "/"),
      requestHeaders: [
        "Referer": "https://developer.apple.com/",
        "User-Agent": "CottonPeakMeasure/1.0"
      ],
      fileName: "bipbop-fmp4-v2",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    // Media playlist only: measures fMP4 assembly without a separate audio mux.
    let audioOutput = try await audioEngine.download(
      file: audioFile,
      chosenQuality: nil,
      preference: .highest,
      durationSeconds: nil,
      progress: { _ in audioSampler.sample() }
    )
    audioSampler.sample()
    let audioAssembled = (try FileManager.default.attributesOfItem(atPath: audioOutput.path)[.size] as? NSNumber)?
      .int64Value ?? 0
    let audioRatio = audioAssembled > 0 ? Double(audioSampler.peakBytes) / Double(audioAssembled) : 0
    print(
      "HLS_PEAK_MEASURE_FMP4 assembled=\(audioAssembled) peak=\(audioSampler.peakBytes) ratio=\(audioRatio)"
    )
    #expect(audioAssembled > 0)

    let muxDocuments = FileManager.default.temporaryDirectory
      .appendingPathComponent("peak-mux-docs-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: muxDocuments, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: muxDocuments) }
    let muxSampler = PeakDiskSampler(documentsDirectory: muxDocuments)
    muxSampler.start()
    let muxEngine = HLSManualDownloadEngine(documentsDirectory: muxDocuments)
    let muxFile = HLSManualDownloadFile(
      url: URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8")
        ?? URL(fileURLWithPath: "/"),
      requestHeaders: [
        "Referer": "https://developer.apple.com/",
        "User-Agent": "CottonPeakMeasure/1.0"
      ],
      fileName: "bipbop-fmp4-master",
      excludeFromBackup: true,
      sourceMarkedProtected: false
    )
    let muxOutput = try await muxEngine.download(
      file: muxFile,
      chosenQuality: nil,
      preference: .lowest,
      durationSeconds: nil,
      progress: { _ in muxSampler.sample() }
    )
    muxSampler.sample()
    let muxAssembled = (try FileManager.default.attributesOfItem(atPath: muxOutput.path)[.size] as? NSNumber)?
      .int64Value ?? 0
    let muxRatio = muxAssembled > 0 ? Double(muxSampler.peakBytes) / Double(muxAssembled) : 0
    print("HLS_PEAK_MEASURE_MUX assembled=\(muxAssembled) peak=\(muxSampler.peakBytes) ratio=\(muxRatio)")
    #expect(muxAssembled > 0)
  }
}

private final class PeakDiskSampler: @unchecked Sendable {
  private let lock = NSLock()
  private let documentsDirectory: URL
  private(set) var peakBytes: Int64 = 0
  private var timer: DispatchSourceTimer?

  init(documentsDirectory: URL) {
    self.documentsDirectory = documentsDirectory
  }

  func start() {
    let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
    timer.schedule(deadline: .now(), repeating: .milliseconds(10))
    timer.setEventHandler { [weak self] in
      self?.sample()
    }
    timer.resume()
    self.timer = timer
  }

  func sample() {
    let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("cotton-hls-manual", isDirectory: true)
    let bytes = directorySize(tempRoot) + directorySize(documentsDirectory)
    lock.lock()
    peakBytes = max(peakBytes, bytes)
    lock.unlock()
  }

  private func directorySize(_ url: URL) -> Int64 {
    guard let enumerator = FileManager.default.enumerator(
      at: url,
      includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
    ) else {
      return 0
    }
    var total: Int64 = 0
    for case let fileURL as URL in enumerator {
      let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
      if values?.isRegularFile != false {
        total += Int64(values?.fileSize ?? 0)
      }
    }
    return total
  }
}
