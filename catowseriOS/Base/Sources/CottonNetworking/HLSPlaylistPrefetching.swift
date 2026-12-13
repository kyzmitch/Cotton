//
//  HLSPlaylistPrefetching.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

public protocol HLSPlaylistTextFetching: Sendable {
  func fetchPlaylistText(url: URL, requestHeaders: [String: String]) async throws -> String
}

public struct URLSessionHLSPlaylistTextFetcher: HLSPlaylistTextFetching {
  public init() {}

  public func fetchPlaylistText(url: URL, requestHeaders: [String: String]) async throws -> String {
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    for (key, value) in requestHeaders {
      request.setValue(value, forHTTPHeaderField: key)
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode) else {
      let status = (response as? HTTPURLResponse)?.statusCode ?? -1
      throw DownloadError.httpStatus(status)
    }
    guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
      throw DownloadError.networkError("could not decode HLS playlist text")
    }
    return text
  }
}

@available(macOS 13, iOS 16, *)
public protocol HLSAssetDRMReading: Sendable {
  func hasProtectedContent(playlistURL: URL, requestHeaders: [String: String]) async throws -> Bool
}

@available(macOS 13, iOS 16, *)
public struct AVFoundationHLSAssetDRMReader: HLSAssetDRMReading {
  public init() {}

  public func hasProtectedContent(playlistURL: URL, requestHeaders: [String: String]) async throws -> Bool {
    let options = HLSAssetURLRequestContext.avURLAssetOptions(url: playlistURL, requestHeaders: requestHeaders)
    let asset = AVURLAsset(url: playlistURL, options: options)
    return try await asset.load(.hasProtectedContent)
  }
}

@available(macOS 13, iOS 16, *)
public struct HLSPlaylistPreflightChecker: Sendable {
  private let playlistFetcher: any HLSPlaylistTextFetching
  private let drmReader: (any HLSAssetDRMReading)?

  public init(
    playlistFetcher: any HLSPlaylistTextFetching = URLSessionHLSPlaylistTextFetcher(),
    drmReader: (any HLSAssetDRMReading)? = nil
  ) {
    self.playlistFetcher = playlistFetcher
    self.drmReader = drmReader
  }

  public func check(
    playlistURL: URL,
    requestHeaders: [String: String],
    sourceMarkedProtected: Bool
  ) async throws -> HLSDownloadRefusal? {
    if sourceMarkedProtected {
      return .sourceMarkedProtected
    }
    let playlistText = try await playlistFetcher.fetchPlaylistText(
      url: playlistURL,
      requestHeaders: requestHeaders
    )
    if let textRefusal = HLSPlaylistTextScanner.scan(playlistText) {
      return textRefusal
    }
    if let drmReader {
      if try await drmReader.hasProtectedContent(playlistURL: playlistURL, requestHeaders: requestHeaders) {
        return .drmProtected
      }
    }
    return nil
  }
}
