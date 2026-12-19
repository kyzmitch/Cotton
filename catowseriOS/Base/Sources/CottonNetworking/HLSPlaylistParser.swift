//
//  HLSPlaylistParser.swift
//  CottonNetworking
//

import Foundation

public struct HLSByteRange: Equatable, Sendable {
  public let length: Int
  public let offset: Int?

  public init(length: Int, offset: Int?) {
    self.length = length
    self.offset = offset
  }

  public var httpRangeHeader: String? {
    guard let offset else { return nil }
    let end = offset + length - 1
    return "bytes=\(offset)-\(end)"
  }
}

public enum HLSKeyMethod: Equatable, Sendable {
  case none
  case aes128
  case sampleAES
  case other(String)
}

public struct HLSEncryptionKey: Equatable, Sendable {
  public let method: HLSKeyMethod
  public let uri: URL?
  public let iv: Data?
  public let keyFormat: String?

  public init(method: HLSKeyMethod, uri: URL?, iv: Data?, keyFormat: String?) {
    self.method = method
    self.uri = uri
    self.iv = iv
    self.keyFormat = keyFormat
  }
}

public struct HLSInitMap: Equatable, Sendable {
  public let uri: URL
  public let byteRange: HLSByteRange?

  public init(uri: URL, byteRange: HLSByteRange?) {
    self.uri = uri
    self.byteRange = byteRange
  }
}

public struct HLSMediaSegment: Equatable, Sendable {
  public let uri: URL
  public let duration: Double
  public let byteRange: HLSByteRange?
  public let key: HLSEncryptionKey?
  public let mediaSequence: Int

  public init(
    uri: URL,
    duration: Double,
    byteRange: HLSByteRange?,
    key: HLSEncryptionKey?,
    mediaSequence: Int
  ) {
    self.uri = uri
    self.duration = duration
    self.byteRange = byteRange
    self.key = key
    self.mediaSequence = mediaSequence
  }
}

public struct HLSAudioRendition: Equatable, Sendable {
  public let groupID: String
  public let name: String?
  public let uri: URL?
  public let isDefault: Bool
  public let channels: String?

  public init(groupID: String, name: String?, uri: URL?, isDefault: Bool, channels: String?) {
    self.groupID = groupID
    self.name = name
    self.uri = uri
    self.isDefault = isDefault
    self.channels = channels
  }
}

public struct HLSMasterVariant: Equatable, Sendable {
  public let uri: URL
  public let bandwidth: Int?
  public let averageBandwidth: Int?
  public let resolution: VideoQualityResolution?
  public let frameRate: Double?
  public let codecs: String?
  public let audioGroup: String?
  public let isIFrameOnly: Bool

  public init(
    uri: URL,
    bandwidth: Int?,
    averageBandwidth: Int?,
    resolution: VideoQualityResolution?,
    frameRate: Double?,
    codecs: String?,
    audioGroup: String?,
    isIFrameOnly: Bool
  ) {
    self.uri = uri
    self.bandwidth = bandwidth
    self.averageBandwidth = averageBandwidth
    self.resolution = resolution
    self.frameRate = frameRate
    self.codecs = codecs
    self.audioGroup = audioGroup
    self.isIFrameOnly = isIFrameOnly
  }
}

public struct HLSMasterPlaylist: Equatable, Sendable {
  public let variants: [HLSMasterVariant]
  public let audioRenditions: [HLSAudioRendition]
  public let sessionKeys: [HLSEncryptionKey]

  public init(
    variants: [HLSMasterVariant],
    audioRenditions: [HLSAudioRendition],
    sessionKeys: [HLSEncryptionKey]
  ) {
    self.variants = variants
    self.audioRenditions = audioRenditions
    self.sessionKeys = sessionKeys
  }
}

public struct HLSMediaPlaylist: Equatable, Sendable {
  public let mediaSequence: Int
  public let hasEndList: Bool
  public let map: HLSInitMap?
  public let segments: [HLSMediaSegment]

  public init(
    mediaSequence: Int,
    hasEndList: Bool,
    map: HLSInitMap?,
    segments: [HLSMediaSegment]
  ) {
    self.mediaSequence = mediaSequence
    self.hasEndList = hasEndList
    self.map = map
    self.segments = segments
  }

  public var isFMP4: Bool { map != nil }
}

public enum HLSParsedPlaylist: Equatable, Sendable {
  case master(HLSMasterPlaylist)
  case media(HLSMediaPlaylist)
}

public enum HLSPlaylistParser {
  public static func parse(_ text: String, baseURL: URL) -> HLSParsedPlaylist {
    let lines = text
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespaces) }

    if lines.contains(where: { $0.hasPrefix("#EXT-X-STREAM-INF:") || $0.hasPrefix("#EXT-X-I-FRAME-STREAM-INF:") }) {
      return .master(parseMaster(lines: lines, baseURL: baseURL))
    }
    return .media(parseMedia(lines: lines, baseURL: baseURL))
  }

  private static func parseMaster(lines: [String], baseURL: URL) -> HLSMasterPlaylist {
    var variants: [HLSMasterVariant] = []
    var audio: [HLSAudioRendition] = []
    var sessionKeys: [HLSEncryptionKey] = []
    var pendingStream: [String: String]?
    var pendingIFrame = false

    for line in lines {
      if line.hasPrefix("#EXT-X-MEDIA:") {
        let attrs = HLSAttributeParser.parse(String(line.dropFirst("#EXT-X-MEDIA:".count)))
        if attrs["TYPE"]?.uppercased() == "AUDIO" {
          audio.append(
            HLSAudioRendition(
              groupID: attrs["GROUP-ID"] ?? "",
              name: attrs["NAME"],
              uri: resolvedURL(attrs["URI"], baseURL: baseURL),
              isDefault: attrs["DEFAULT"]?.uppercased() == "YES",
              channels: attrs["CHANNELS"]
            )
          )
        }
        continue
      }
      if line.hasPrefix("#EXT-X-SESSION-KEY:") {
        if let key = parseKey(String(line.dropFirst("#EXT-X-SESSION-KEY:".count)), baseURL: baseURL) {
          sessionKeys.append(key)
        }
        continue
      }
      if line.hasPrefix("#EXT-X-STREAM-INF:") {
        pendingStream = HLSAttributeParser.parse(String(line.dropFirst("#EXT-X-STREAM-INF:".count)))
        pendingIFrame = false
        continue
      }
      if line.hasPrefix("#EXT-X-I-FRAME-STREAM-INF:") {
        let attrs = HLSAttributeParser.parse(String(line.dropFirst("#EXT-X-I-FRAME-STREAM-INF:".count)))
        if let uri = resolvedURL(attrs["URI"], baseURL: baseURL) {
          variants.append(makeVariant(attrs: attrs, uri: uri, isIFrameOnly: true))
        }
        continue
      }
      if line.hasPrefix("#") || line.isEmpty {
        continue
      }
      if let attrs = pendingStream, let uri = resolvedURL(line, baseURL: baseURL) {
        variants.append(makeVariant(attrs: attrs, uri: uri, isIFrameOnly: pendingIFrame))
        pendingStream = nil
      }
    }

    return HLSMasterPlaylist(variants: variants, audioRenditions: audio, sessionKeys: sessionKeys)
  }

  private static func parseMedia(lines: [String], baseURL: URL) -> HLSMediaPlaylist {
    var mediaSequence = 0
    var hasEndList = false
    var map: HLSInitMap?
    var segments: [HLSMediaSegment] = []
    var currentKey: HLSEncryptionKey?
    var pendingDuration: Double?
    var pendingByteRange: HLSByteRange?
    var nextImplicitOffset = 0
    var lastRangeURI: URL?

    for line in lines {
      if line.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") {
        mediaSequence = Int(line.dropFirst("#EXT-X-MEDIA-SEQUENCE:".count)) ?? 0
        continue
      }
      if line == "#EXT-X-ENDLIST" {
        hasEndList = true
        continue
      }
      if line.hasPrefix("#EXT-X-MAP:") {
        let attrs = HLSAttributeParser.parse(String(line.dropFirst("#EXT-X-MAP:".count)))
        if let uri = resolvedURL(attrs["URI"], baseURL: baseURL) {
          let range = parseByteRange(attrs["BYTERANGE"], implicitOffset: 0)
          map = HLSInitMap(uri: uri, byteRange: range)
          if let range, range.offset != nil {
            nextImplicitOffset = (range.offset ?? 0) + range.length
            lastRangeURI = uri
          }
        }
        continue
      }
      if line.hasPrefix("#EXT-X-KEY:") {
        currentKey = parseKey(String(line.dropFirst("#EXT-X-KEY:".count)), baseURL: baseURL)
        continue
      }
      if line.hasPrefix("#EXTINF:") {
        let payload = String(line.dropFirst("#EXTINF:".count))
        let durationText = payload.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false).first
        pendingDuration = durationText.flatMap { Double($0) }
        continue
      }
      if line.hasPrefix("#EXT-X-BYTERANGE:") {
        let raw = String(line.dropFirst("#EXT-X-BYTERANGE:".count))
        pendingByteRange = parseByteRange(raw, implicitOffset: nextImplicitOffset)
        continue
      }
      if line.hasPrefix("#") || line.isEmpty {
        continue
      }
      guard let duration = pendingDuration, let uri = resolvedURL(line, baseURL: baseURL) else {
        continue
      }
      var range = pendingByteRange
      if var unresolved = range, unresolved.offset == nil {
        let offset = (lastRangeURI == uri) ? nextImplicitOffset : 0
        unresolved = HLSByteRange(length: unresolved.length, offset: offset)
        range = unresolved
      }
      if let range, let offset = range.offset {
        nextImplicitOffset = offset + range.length
        lastRangeURI = uri
      }
      segments.append(
        HLSMediaSegment(
          uri: uri,
          duration: duration,
          byteRange: range,
          key: currentKey,
          mediaSequence: mediaSequence + segments.count
        )
      )
      pendingDuration = nil
      pendingByteRange = nil
    }

    return HLSMediaPlaylist(
      mediaSequence: mediaSequence,
      hasEndList: hasEndList,
      map: map,
      segments: segments
    )
  }

  private static func makeVariant(
    attrs: [String: String],
    uri: URL,
    isIFrameOnly: Bool
  ) -> HLSMasterVariant {
    HLSMasterVariant(
      uri: uri,
      bandwidth: attrs["BANDWIDTH"].flatMap(Int.init),
      averageBandwidth: attrs["AVERAGE-BANDWIDTH"].flatMap(Int.init),
      resolution: parseResolution(attrs["RESOLUTION"]),
      frameRate: attrs["FRAME-RATE"].flatMap(Double.init),
      codecs: attrs["CODECS"],
      audioGroup: attrs["AUDIO"],
      isIFrameOnly: isIFrameOnly
    )
  }

  private static func parseKey(_ raw: String, baseURL: URL) -> HLSEncryptionKey? {
    let attrs = HLSAttributeParser.parse(raw)
    let methodRaw = attrs["METHOD"]?.uppercased() ?? "NONE"
    let method: HLSKeyMethod
    switch methodRaw {
    case "NONE":
      method = .none
    case "AES-128":
      method = .aes128
    case "SAMPLE-AES", "SAMPLE-AES-CTR":
      method = .sampleAES
    default:
      method = .other(methodRaw)
    }
    return HLSEncryptionKey(
      method: method,
      uri: resolvedURL(attrs["URI"], baseURL: baseURL),
      iv: parseIV(attrs["IV"]),
      keyFormat: attrs["KEYFORMAT"]
    )
  }

  private static func parseResolution(_ raw: String?) -> VideoQualityResolution? {
    guard let raw else { return nil }
    let parts = raw.lowercased().split(separator: "x")
    guard parts.count == 2, let width = Int(parts[0]), let height = Int(parts[1]) else {
      return nil
    }
    return VideoQualityResolution(width: width, height: height)
  }

  private static func parseByteRange(_ raw: String?, implicitOffset: Int) -> HLSByteRange? {
    guard let raw, !raw.isEmpty else { return nil }
    let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
    let parts = cleaned.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
    guard let length = Int(parts[0]) else { return nil }
    if parts.count == 2, let offset = Int(parts[1]) {
      return HLSByteRange(length: length, offset: offset)
    }
    return HLSByteRange(length: length, offset: implicitOffset)
  }

  private static func parseIV(_ raw: String?) -> Data? {
    guard var hex = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !hex.isEmpty else {
      return nil
    }
    if hex.hasPrefix("0x") || hex.hasPrefix("0X") {
      hex = String(hex.dropFirst(2))
    }
    if hex.count % 2 == 1 {
      hex = "0" + hex
    }
    var data = Data()
    var index = hex.startIndex
    while index < hex.endIndex {
      let next = hex.index(index, offsetBy: 2)
      guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
      data.append(byte)
      index = next
    }
    if data.count < 16 {
      data = Data(repeating: 0, count: 16 - data.count) + data
    }
    return data.count == 16 ? data : nil
  }

  static func resolvedURL(_ raw: String?, baseURL: URL) -> URL? {
    guard let raw, !raw.isEmpty else { return nil }
    if let absolute = URL(string: raw), absolute.scheme != nil {
      return absolute
    }
    return URL(string: raw, relativeTo: baseURL)?.absoluteURL
  }
}

enum HLSAttributeParser {
  static func parse(_ input: String) -> [String: String] {
    var result: [String: String] = [:]
    var index = input.startIndex
    while index < input.endIndex {
      while index < input.endIndex, input[index] == "," || input[index] == " " {
        index = input.index(after: index)
      }
      guard index < input.endIndex else { break }
      guard let equals = input[index...].firstIndex(of: "=") else { break }
      let key = String(input[index..<equals]).trimmingCharacters(in: .whitespaces)
      index = input.index(after: equals)
      let value: String
      if index < input.endIndex, input[index] == "\"" {
        index = input.index(after: index)
        let start = index
        while index < input.endIndex, input[index] != "\"" {
          index = input.index(after: index)
        }
        value = String(input[start..<index])
        if index < input.endIndex {
          index = input.index(after: index)
        }
      } else {
        let start = index
        while index < input.endIndex, input[index] != "," {
          index = input.index(after: index)
        }
        value = String(input[start..<index]).trimmingCharacters(in: .whitespaces)
      }
      if !key.isEmpty {
        result[key] = value
      }
    }
    return result
  }
}

public enum HLSCodecSupport {
  public static func isAssemblable(codecs: String?) -> Bool {
    guard let codecs, !codecs.trimmingCharacters(in: .whitespaces).isEmpty else {
      return true
    }
    let tokens = codecs
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    var sawVideo = false
    var sawAudio = false
    for token in tokens {
      if isUnsupported(token) {
        return false
      }
      if isAVC(token) {
        sawVideo = true
      } else if isAAC(token) {
        sawAudio = true
      } else if token.hasPrefix("avc") || token.hasPrefix("mp4a") {
        return false
      } else if looksLikeVideo(token) || looksLikeAudio(token) {
        return false
      }
    }
    _ = sawVideo
    _ = sawAudio
    return true
  }

  private static func isAVC(_ token: String) -> Bool {
    token.hasPrefix("avc1") || token.hasPrefix("avc3")
  }

  private static func isAAC(_ token: String) -> Bool {
    token.hasPrefix("mp4a")
  }

  private static func isUnsupported(_ token: String) -> Bool {
    let prefixes = ["hvc1", "hev1", "dvh1", "dvhe", "vp09", "vp08", "av01", "ac-3", "ec-3", "ac-4", "opus", "fLaC", "flac"]
    return prefixes.contains { token.hasPrefix($0.lowercased()) }
  }

  private static func looksLikeVideo(_ token: String) -> Bool {
    token.hasPrefix("avc") || token.hasPrefix("hvc") || token.hasPrefix("hev") || token.hasPrefix("vp")
      || token.hasPrefix("av01")
  }

  private static func looksLikeAudio(_ token: String) -> Bool {
    token.hasPrefix("mp4a") || token.hasPrefix("ac-") || token.hasPrefix("ec-") || token.hasPrefix("opus")
  }
}

extension HLSMasterPlaylist {
  public func videoQualityOptions(durationSeconds: Double?) -> [VideoQualityOption] {
    let descriptors = variants.enumerated().compactMap { index, variant -> HLSVariantDescriptor? in
      guard !variant.isIFrameOnly else { return nil }
      guard HLSCodecSupport.isAssemblable(codecs: variant.codecs) else { return nil }
      if let group = variant.audioGroup,
        let rendition = preferredAudioRendition(groupID: group),
        rendition.uri != nil,
        let audioCodecs = audioCodecHint(for: variant),
        !HLSCodecSupport.isAssemblable(codecs: audioCodecs) {
        return nil
      }
      let width = Double(variant.resolution?.width ?? 0)
      let height = Double(variant.resolution?.height ?? 0)
      return HLSVariantDescriptor(
        sourceVariantIndex: index,
        presentationWidth: width,
        presentationHeight: height,
        peakBitRate: variant.bandwidth.map(Double.init),
        averageBitRate: variant.averageBandwidth.map(Double.init),
        frameRate: variant.frameRate,
        codecs: variant.codecs,
        hasVideo: variant.resolution != nil || (variant.codecs?.lowercased().contains("avc") ?? true),
        isIFrameOnly: false,
        isDecodable: true
      )
    }
    return descriptors.videoQualityOptions(durationSeconds: durationSeconds)
  }

  public func preferredAudioRendition(groupID: String) -> HLSAudioRendition? {
    let group = audioRenditions.filter { $0.groupID == groupID }
    return group.first(where: \.isDefault) ?? group.first
  }

  private func audioCodecHint(for variant: HLSMasterVariant) -> String? {
    guard let codecs = variant.codecs else { return nil }
    let tokens = codecs.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    return tokens.first { token in
      let lower = token.lowercased()
      return lower.hasPrefix("mp4a") || lower.hasPrefix("ac-") || lower.hasPrefix("ec-") || lower.hasPrefix("opus")
    }
  }
}
