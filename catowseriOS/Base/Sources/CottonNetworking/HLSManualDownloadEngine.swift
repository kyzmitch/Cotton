//
//  HLSManualDownloadEngine.swift
//  CottonNetworking
//

import Foundation

public struct HLSManualDownloadEngine: Sendable {
  private let playlistFetcher: any HLSPlaylistTextFetching
  private let byteFetcher: any HLSByteFetching
  private let segmentDownloader: HLSBoundedSegmentDownloader
  private let transmuxer: any HLSTransportStreamTransmuxing
  private let muxer: any HLSAudioVideoMuxing
  private let documentsDirectory: URL?

  public init(
    playlistFetcher: (any HLSPlaylistTextFetching)? = nil,
    byteFetcher: any HLSByteFetching = URLSessionHLSByteFetcher(),
    transmuxer: any HLSTransportStreamTransmuxing = HLSMuxJSTransmuxer(),
    muxer: any HLSAudioVideoMuxing = AVFoundationHLSAudioVideoMuxer(),
    documentsDirectory: URL? = nil,
    concurrency: Int = HLSBoundedSegmentDownloader.defaultConcurrency
  ) {
    self.byteFetcher = byteFetcher
    self.playlistFetcher = playlistFetcher ?? HLSPlaylistHeaderFetcher(bytes: byteFetcher)
    self.segmentDownloader = HLSBoundedSegmentDownloader(fetcher: byteFetcher, concurrency: concurrency)
    self.transmuxer = transmuxer
    self.muxer = muxer
    self.documentsDirectory = documentsDirectory
  }

  public func qualityOptions(
    playlistURL: URL,
    requestHeaders: [String: String],
    durationSeconds: Double?,
    sourceMarkedProtected: Bool
  ) async throws -> [VideoQualityOption] {
    let loaded = try await loadPlaylist(url: playlistURL, requestHeaders: requestHeaders)
    if let refusal = HLSManualRefusal.evaluate(
      playlistText: loaded.text,
      parsed: loaded.parsed,
      sourceMarkedProtected: sourceMarkedProtected
    ) {
      throw DownloadError.hlsRefused(refusal)
    }
    switch loaded.parsed {
    case .master(let master):
      return master.videoQualityOptions(durationSeconds: durationSeconds)
    case .media:
      return [
        VideoQualityOption(
          id: "hls-variant-0",
          variantIndex: 0,
          peakBitRate: nil,
          averageBitRate: nil,
          resolution: nil,
          frameRate: nil,
          codecs: nil,
          estimatedBytes: nil
        )
      ]
    }
  }

  public func download(
    file: HLSManualDownloadFile,
    chosenQuality: VideoQualityOption?,
    preference: HLSVariantPreference,
    durationSeconds: Double?,
    progress: @escaping @Sendable (Progress) -> Void
  ) async throws -> URL {
    let headers = file.requestHeaders
    let sourceMarkedProtected = file.sourceMarkedProtected
    let tempDirectory = try HLSTemporaryStore.makeDirectory()
    var assembledTemp: URL?
    defer {
      HLSTemporaryStore.remove(tempDirectory)
      if let assembledTemp {
        HLSTemporaryStore.remove(assembledTemp)
      }
    }

    do {
      try Task.checkCancellation()
      let loaded = try await loadPlaylist(url: file.url, requestHeaders: headers)
      if let refusal = HLSManualRefusal.evaluate(
        playlistText: loaded.text,
        parsed: loaded.parsed,
        sourceMarkedProtected: sourceMarkedProtected
      ) {
        throw DownloadError.hlsRefused(refusal)
      }

      let selection = try await resolveSelection(
        loaded: loaded,
        chosenQuality: chosenQuality,
        preference: preference,
        durationSeconds: durationSeconds,
        requestHeaders: headers
      )
      if let refusal = HLSManualRefusal.evaluate(
        playlistText: selection.mediaText,
        parsed: .media(selection.media),
        sourceMarkedProtected: false
      ) {
        throw DownloadError.hlsRefused(refusal)
      }

      let videoFile = try await downloadAndAssemblePlaylist(
        selection.media,
        playlistURL: selection.mediaURL,
        requestHeaders: headers,
        tempDirectory: tempDirectory.appendingPathComponent("video", isDirectory: true),
        progressBase: 0,
        progressSpan: selection.audio == nil ? 1 : 0.7,
        progress: progress
      )

      let outputTemp: URL
      if let audio = selection.audio {
        if let refusal = HLSManualRefusal.evaluate(
          playlistText: audio.text,
          parsed: .media(audio.playlist),
          sourceMarkedProtected: false
        ) {
          throw DownloadError.hlsRefused(refusal)
        }
        let audioFile = try await downloadAndAssemblePlaylist(
          audio.playlist,
          playlistURL: audio.url,
          requestHeaders: headers,
          tempDirectory: tempDirectory.appendingPathComponent("audio", isDirectory: true),
          progressBase: 0.7,
          progressSpan: 0.25,
          progress: progress
        )
        outputTemp = tempDirectory.appendingPathComponent("assembled.mp4")
        do {
          try await muxer.mux(videoFile: videoFile, audioFile: audioFile, outputFile: outputTemp)
        } catch {
          throw DownloadError.hlsAssemblyUnsupported
        }
      } else {
        outputTemp = videoFile
      }

      assembledTemp = outputTemp
      let finalURL = try writeToDocuments(tempFile: outputTemp, file: file)
      assembledTemp = nil
      progress(Progress.discreteProgress(totalUnitCount: 1))
      return finalURL
    } catch is CancellationError {
      throw DownloadError.networkError(URLError(.cancelled).localizedDescription)
    }
  }

  private func loadPlaylist(url: URL, requestHeaders: [String: String]) async throws -> LoadedPlaylist {
    let text = try await playlistFetcher.fetchPlaylistText(url: url, requestHeaders: requestHeaders)
    return LoadedPlaylist(url: url, text: text, parsed: HLSPlaylistParser.parse(text, baseURL: url))
  }

  private func resolveSelection(
    loaded: LoadedPlaylist,
    chosenQuality: VideoQualityOption?,
    preference: HLSVariantPreference,
    durationSeconds: Double?,
    requestHeaders: [String: String]
  ) async throws -> ResolvedSelection {
    switch loaded.parsed {
    case .media(let media):
      return ResolvedSelection(mediaURL: loaded.url, mediaText: loaded.text, media: media, audio: nil)
    case .master(let master):
      let options = master.videoQualityOptions(durationSeconds: durationSeconds)
      let chosen = chosenQuality
        ?? options.optionFallback(preference: preference)
      guard let chosen, master.variants.indices.contains(chosen.variantIndex) else {
        throw DownloadError.hlsAssemblyUnsupported
      }
      let variant = master.variants[chosen.variantIndex]
      guard HLSCodecSupport.isAssemblable(codecs: variant.codecs) else {
        throw DownloadError.hlsAssemblyUnsupported
      }
      let mediaLoaded = try await loadPlaylist(url: variant.uri, requestHeaders: requestHeaders)
      guard case .media(let media) = mediaLoaded.parsed else {
        throw DownloadError.networkError("HLS variant did not point at a media playlist")
      }
      var audioSelection: AudioSelection?
      if let group = variant.audioGroup,
        let rendition = master.preferredAudioRendition(groupID: group),
        let audioURL = rendition.uri {
        let audioLoaded = try await loadPlaylist(url: audioURL, requestHeaders: requestHeaders)
        guard case .media(let audioPlaylist) = audioLoaded.parsed else {
          throw DownloadError.hlsAssemblyUnsupported
        }
        audioSelection = AudioSelection(url: audioURL, text: audioLoaded.text, playlist: audioPlaylist)
      }
      return ResolvedSelection(
        mediaURL: variant.uri,
        mediaText: mediaLoaded.text,
        media: media,
        audio: audioSelection
      )
    }
  }

  private func downloadAndAssemblePlaylist(
    _ playlist: HLSMediaPlaylist,
    playlistURL: URL,
    requestHeaders: [String: String],
    tempDirectory: URL,
    progressBase: Double,
    progressSpan: Double,
    progress: @escaping @Sendable (Progress) -> Void
  ) async throws -> URL {
    try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    var keyCache: [URL: Data] = [:]
    var initData: Data?
    if let map = playlist.map {
      var data = try await byteFetcher.fetch(
        url: map.uri,
        requestHeaders: requestHeaders,
        byteRange: map.byteRange
      )
      data = try await decryptIfNeeded(
        data,
        key: playlist.segments.first?.key,
        mediaSequence: playlist.mediaSequence,
        requestHeaders: requestHeaders,
        keyCache: &keyCache
      )
      initData = data
    }

    let segmentRequests = playlist.segments.enumerated().map { index, segment in
      HLSSegmentDownloadRequest(
        url: segment.uri,
        byteRange: segment.byteRange,
        destination: tempDirectory.appendingPathComponent("seg-\(index)")
      )
    }
    try await segmentDownloader.download(segmentRequests, requestHeaders: requestHeaders) { done, total in
      let fraction = progressBase + progressSpan * (Double(done) / Double(max(total, 1)))
      let reported = Progress(totalUnitCount: 1000)
      reported.completedUnitCount = Int64((fraction * 1000).rounded())
      progress(reported)
    }

    var mediaSegments: [Data] = []
    for (index, segment) in playlist.segments.enumerated() {
      try Task.checkCancellation()
      let fileURL = tempDirectory.appendingPathComponent("seg-\(index)")
      var data = try Data(contentsOf: fileURL)
      data = try await decryptIfNeeded(
        data,
        key: segment.key,
        mediaSequence: segment.mediaSequence,
        requestHeaders: requestHeaders,
        keyCache: &keyCache
      )
      mediaSegments.append(data)
    }

    let assembled = tempDirectory.appendingPathComponent("assembled.mp4")
    if let initData {
      try HLSFMP4Assembler.assemble(initSegment: initData, mediaSegments: mediaSegments, to: assembled)
    } else if mediaSegments.contains(where: { HLSFMP4Assembler.looksLikeFMP4($0) }) {
      var combined = Data()
      for segment in mediaSegments { combined.append(segment) }
      try combined.write(to: assembled, options: .atomic)
    } else {
      let mp4 = try transmuxer.transmux(segments: mediaSegments)
      try mp4.write(to: assembled, options: .atomic)
    }
    for index in playlist.segments.indices {
      try? FileManager.default.removeItem(at: tempDirectory.appendingPathComponent("seg-\(index)"))
    }
    _ = playlistURL
    return assembled
  }

  private func decryptIfNeeded(
    _ data: Data,
    key: HLSEncryptionKey?,
    mediaSequence: Int,
    requestHeaders: [String: String],
    keyCache: inout [URL: Data]
  ) async throws -> Data {
    guard let key, key.method == .aes128 else { return data }
    guard let keyURL = key.uri else {
      throw DownloadError.networkError("AES-128 playlist is missing a key URI")
    }
    let keyData: Data
    if let cached = keyCache[keyURL] {
      keyData = cached
    } else {
      keyData = try await byteFetcher.fetch(url: keyURL, requestHeaders: requestHeaders, byteRange: nil)
      keyCache[keyURL] = keyData
    }
    let iv = HLSAES128Decryptor.initializationVector(playlistIV: key.iv, mediaSequence: mediaSequence)
    return try HLSAES128Decryptor.decrypt(data, key: keyData, iv: iv)
  }

  private func writeToDocuments(tempFile: URL, file: HLSManualDownloadFile) throws -> URL {
    let documents = try documentsDirectory ?? DownloadStorage.documentsDirectory()
    let safeName = file.fileName.replacingOccurrences(of: " ", with: "_")
    let finalURL = documents.appendingPathComponent("\(safeName).mp4")
    if FileManager.default.fileExists(atPath: finalURL.path) {
      try FileManager.default.removeItem(at: finalURL)
    }
    try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    do {
      try FileManager.default.moveItem(at: tempFile, to: finalURL)
    } catch {
      try FileManager.default.copyItem(at: tempFile, to: finalURL)
    }
    var values = URLResourceValues()
    values.isExcludedFromBackup = file.excludeFromBackup
    var mutable = finalURL
    try mutable.setResourceValues(values)
    return finalURL
  }
}

public struct HLSManualDownloadFile: Sendable {
  public let url: URL
  public let requestHeaders: [String: String]
  public let fileName: String
  public let excludeFromBackup: Bool
  public let sourceMarkedProtected: Bool

  public init(
    url: URL,
    requestHeaders: [String: String],
    fileName: String,
    excludeFromBackup: Bool,
    sourceMarkedProtected: Bool
  ) {
    self.url = url
    self.requestHeaders = requestHeaders
    self.fileName = fileName
    self.excludeFromBackup = excludeFromBackup
    self.sourceMarkedProtected = sourceMarkedProtected
  }

  public init(file: Downloadable) {
    self.init(
      url: file.url,
      requestHeaders: file.requestHeaders,
      fileName: file.fileName,
      excludeFromBackup: file.excludeFromBackup,
      sourceMarkedProtected: (file as? HLSProtectionFlagProviding)?.sourceMarkedProtected ?? false
    )
  }
}

private struct LoadedPlaylist {
  let url: URL
  let text: String
  let parsed: HLSParsedPlaylist
}

private struct AudioSelection {
  let url: URL
  let text: String
  let playlist: HLSMediaPlaylist
}

private struct ResolvedSelection {
  let mediaURL: URL
  let mediaText: String
  let media: HLSMediaPlaylist
  let audio: AudioSelection?
}

private extension Array where Element == VideoQualityOption {
  func optionFallback(preference: HLSVariantPreference) -> VideoQualityOption? {
    switch preference {
    case .highest:
      return first
    case .lowest:
      return last
    }
  }
}
