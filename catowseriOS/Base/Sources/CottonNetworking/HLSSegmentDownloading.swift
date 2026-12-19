//
//  HLSSegmentDownloading.swift
//  CottonNetworking
//

import Foundation

public protocol HLSByteFetching: Sendable {
  func fetch(url: URL, requestHeaders: [String: String], byteRange: HLSByteRange?) async throws -> Data
}

public struct URLSessionHLSByteFetcher: HLSByteFetching {
  private let session: URLSession

  public init(session: URLSession = .shared) {
    self.session = session
  }

  public func fetch(url: URL, requestHeaders: [String: String], byteRange: HLSByteRange?) async throws -> Data {
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    for (key, value) in requestHeaders {
      request.setValue(value, forHTTPHeaderField: key)
    }
    if let header = byteRange?.httpRangeHeader {
      request.setValue(header, forHTTPHeaderField: "Range")
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw DownloadError.networkError("HLS request returned a non-HTTP response")
    }
    let accepted = (200..<300).contains(http.statusCode) || http.statusCode == 206
    guard accepted else {
      throw DownloadError.httpStatus(http.statusCode)
    }
    return data
  }
}

public struct HLSPlaylistHeaderFetcher: HLSPlaylistTextFetching {
  private let bytes: any HLSByteFetching

  public init(bytes: any HLSByteFetching = URLSessionHLSByteFetcher()) {
    self.bytes = bytes
  }

  public func fetchPlaylistText(url: URL, requestHeaders: [String: String]) async throws -> String {
    let data = try await bytes.fetch(url: url, requestHeaders: requestHeaders, byteRange: nil)
    guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
      throw DownloadError.networkError("could not decode HLS playlist text")
    }
    return text
  }
}

public struct HLSSegmentDownloadRequest: Sendable {
  public let url: URL
  public let byteRange: HLSByteRange?
  public let destination: URL

  public init(url: URL, byteRange: HLSByteRange?, destination: URL) {
    self.url = url
    self.byteRange = byteRange
    self.destination = destination
  }
}

public final class HLSBoundedSegmentDownloader: @unchecked Sendable {
  public static let defaultConcurrency = 4

  private let fetcher: any HLSByteFetching
  private let concurrency: Int

  public init(
    fetcher: any HLSByteFetching = URLSessionHLSByteFetcher(),
    concurrency: Int = HLSBoundedSegmentDownloader.defaultConcurrency
  ) {
    self.fetcher = fetcher
    self.concurrency = max(1, concurrency)
  }

  public func download(
    _ requests: [HLSSegmentDownloadRequest],
    requestHeaders: [String: String],
    onProgress: (@Sendable (Int, Int) -> Void)? = nil
  ) async throws {
    guard !requests.isEmpty else { return }
    let total = requests.count
    let completed = HLSCompletedCounter()
    try await withThrowingTaskGroup(of: Void.self) { group in
      var nextIndex = 0
      let initial = min(concurrency, requests.count)
      while nextIndex < initial {
        try Task.checkCancellation()
        let request = requests[nextIndex]
        nextIndex += 1
        group.addTask {
          try await self.fetchAndWrite(request, requestHeaders: requestHeaders)
        }
      }
      while try await group.next() != nil {
        try Task.checkCancellation()
        let done = await completed.increment()
        onProgress?(done, total)
        if nextIndex < requests.count {
          let request = requests[nextIndex]
          nextIndex += 1
          group.addTask {
            try await self.fetchAndWrite(request, requestHeaders: requestHeaders)
          }
        }
      }
    }
  }

  private func fetchAndWrite(
    _ request: HLSSegmentDownloadRequest,
    requestHeaders: [String: String]
  ) async throws {
    try Task.checkCancellation()
    let data = try await fetcher.fetch(
      url: request.url,
      requestHeaders: requestHeaders,
      byteRange: request.byteRange
    )
    try Task.checkCancellation()
    try FileManager.default.createDirectory(
      at: request.destination.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try data.write(to: request.destination, options: .atomic)
  }
}

private actor HLSCompletedCounter {
  private var value = 0

  func increment() -> Int {
    value += 1
    return value
  }
}

enum HLSTemporaryStore {
  static func makeDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("cotton-hls-manual", isDirectory: true)
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  static func remove(_ url: URL?) {
    guard let url else { return }
    try? FileManager.default.removeItem(at: url)
  }
}
