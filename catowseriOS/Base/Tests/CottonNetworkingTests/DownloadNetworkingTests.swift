import Alamofire
import Foundation
@preconcurrency import ReactiveSwift
import Testing
@testable import CottonNetworking

private func testURL(_ string: String) throws -> URL {
  try #require(URL(string: string))
}

private func httpResponse(
  url: URL,
  statusCode: Int,
  headerFields: [String: String]? = nil
) throws -> HTTPURLResponse {
  try #require(
    HTTPURLResponse(
      url: url,
      statusCode: statusCode,
      httpVersion: nil,
      headerFields: headerFields
    )
  )
}

@Suite(.serialized)
struct DownloadNetworkingTests {
  private func makeSession() -> Session {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    return Session(configuration: configuration, redirectHandler: HTTPOnlyDownloadRedirectHandler())
  }

  @Test func instagramNamingRegression() throws {
    struct InstagramSample: Downloadable {
      let url: URL
      var hostname: String { "instagram.com" }
      var fileDescription: String { "Sample reel" }
    }
    let sample = InstagramSample(url: try testURL("https://cdn.example/video.mp4"))
    let first = sample.fileName
    let second = sample.fileName
    #expect(first == second)
    #expect(sample.fileExtension == nil)
  }

  @Test func resolvedExtensionPrefersContentDisposition() throws {
    let url = try testURL("https://cdn.example/file")
    let response = try httpResponse(
      url: url,
      statusCode: 200,
      headerFields: ["Content-Disposition": "attachment; filename=\"clip.mp4\""]
    )
    #expect(response.resolvedDownloadFileExtension(requestURL: url, mimeType: nil) == "mp4")
  }

  @Test func headProbeReadsContentLength() async throws {
    let url = try testURL("https://cdn.example/a.mp4")
    StubURLProtocol.handler = { request in
      #expect(request.httpMethod == "HEAD")
      let response = try httpResponse(
        url: url,
        statusCode: 200,
        headerFields: ["Content-Length": "1200"]
      )
      return (response, Data())
    }
    let session = makeSession()
    let info = try await fetchRemoteResourceInfo(url: url, session: session)
      .singleValue()
    #expect(info.contentLength == 1200)
  }

  @Test func getRangeFallbackUsesContentRange() async throws {
    let url = try testURL("https://cdn.example/a.mp4")
    StubURLProtocol.handler = { request in
      if request.httpMethod == "HEAD" {
        let response = try httpResponse(url: url, statusCode: 405, headerFields: [:])
        return (response, Data())
      }
      if request.httpMethod == "GET" {
        #expect(request.value(forHTTPHeaderField: "Range") == "bytes=0-0")
      }
      let response = try httpResponse(
        url: url,
        statusCode: 206,
        headerFields: [
          "Content-Length": "1",
          "Content-Range": "bytes 0-0/2048"
        ]
      )
      return (response, Data([0]))
    }
    let session = makeSession()
    let info = try await fetchRemoteResourceInfo(url: url, session: session)
      .singleValue()
    #expect(info.contentLength == 2048)
  }

  @Test func rangeGetWithStandardContentLengthReturnsTotalNotOneByte() async throws {
    let url = try testURL("https://cdn.example/a.mp4")
    StubURLProtocol.handler = { request in
      if request.httpMethod == "HEAD" {
        let response = try httpResponse(url: url, statusCode: 405, headerFields: [:])
        return (response, Data())
      }
      if request.httpMethod == "GET" {
        #expect(request.value(forHTTPHeaderField: "Range") == "bytes=0-0")
      }
      let response = try httpResponse(
        url: url,
        statusCode: 206,
        headerFields: [
          "Content-Length": "1",
          "Content-Range": "bytes 0-0/1048576"
        ]
      )
      return (response, Data([0]))
    }
    let session = makeSession()
    let info = try await fetchRemoteResourceInfo(url: url, session: session)
      .singleValue()
    #expect(info.contentLength == 1_048_576)
  }

  @Test func headWithoutContentLengthFallsBackToRangeGet() async throws {
    let url = try testURL("https://cdn.example/a.mp4")
    var methods: [String] = []
    StubURLProtocol.handler = { request in
      if let method = request.httpMethod {
        methods.append(method)
      }
      if request.httpMethod == "HEAD" {
        let response = try httpResponse(
          url: url,
          statusCode: 200,
          headerFields: ["Content-Type": "video/mp4"]
        )
        return (response, Data())
      }
      #expect(request.httpMethod == "GET")
      #expect(request.value(forHTTPHeaderField: "Range") == "bytes=0-0")
      let response = try httpResponse(
        url: url,
        statusCode: 206,
        headerFields: [
          "Content-Length": "1",
          "Content-Range": "bytes 0-0/1048576"
        ]
      )
      return (response, Data([0]))
    }
    let session = makeSession()
    let info = try await fetchRemoteResourceInfo(url: url, session: session)
      .singleValue()
    #expect(methods.contains("GET"))
    #expect(info.contentLength == 1_048_576)
  }

  @Test func downloadRequiresCookieHeader() async throws {
    let url = try testURL("https://cdn.example/secret.mp4")
    StubURLProtocol.handler = { request in
      if request.value(forHTTPHeaderField: "Cookie") != "sid=abc" {
        let response = try httpResponse(url: url, statusCode: 403, headerFields: [:])
        return (response, Data())
      }
      let response = try httpResponse(
        url: url,
        statusCode: 200,
        headerFields: ["Content-Length": "4"]
      )
      return (response, Data([1, 2, 3, 4]))
    }
    struct CookieFile: Downloadable {
      let url: URL
      var hostname: String { "cdn.example" }
      var fileDescription: String { "secret" }
      var requestHeaders: [String: String]
      var fileExtension: String? { "mp4" }
    }
    let session = makeSession()
    let producer = download(file: CookieFile(url: url, requestHeaders: ["Cookie": "sid=abc"]), session: session)
    let fileURL = try await producer.completeDownloadURL()
    #expect(FileManager.default.fileExists(atPath: fileURL.path))
    try? FileManager.default.removeItem(at: fileURL)
  }

  @Test func http403LeavesNoFinalFile() async throws {
    let url = try testURL("https://cdn.example/missing.mp4")
    StubURLProtocol.handler = { _ in
      let response = try httpResponse(url: url, statusCode: 404, headerFields: [:])
      return (response, Data())
    }
    struct Plain: Downloadable {
      let url: URL
      let description: String
      var hostname: String { "cdn.example" }
      var fileDescription: String { description }
      var fileExtension: String? { "mp4" }
    }
    let file = Plain(url: url, description: "missing-\(UUID().uuidString)")
    let finalURL = try DownloadStorage.finalLocation(for: file)
    if FileManager.default.fileExists(atPath: finalURL.path) {
      try FileManager.default.removeItem(at: finalURL)
    }
    let session = makeSession()
    do {
      _ = try await download(file: file, session: session).completeDownloadURL()
      Issue.record("Expected failure")
    } catch {
      #expect(FileManager.default.fileExists(atPath: finalURL.path) == false)
    }
  }
}

private extension FileDownloadProducer {
  func completeDownloadURL() async throws -> URL {
    try await withCheckedThrowingContinuation { continuation in
      var completed: URL?
      var resumed = false
      func finish(_ result: Result<URL, Error>) {
        guard !resumed else { return }
        resumed = true
        switch result {
        case .success(let url):
          continuation.resume(returning: url)
        case .failure(let error):
          continuation.resume(throwing: error)
        }
      }
      self.start { event in
        switch event {
        case .value(let value):
          if case .complete(let url) = value {
            completed = url
          }
        case .failed(let error):
          finish(.failure(error))
        case .completed:
          if let completed {
            finish(.success(completed))
          } else {
            finish(.failure(DownloadError.noCorrectDownloadDestination))
          }
        case .interrupted:
          finish(.failure(DownloadError.noCorrectDownloadDestination))
        }
      }
    }
  }
}

private extension RemoteFileInfoProducer {
  func singleValue() async throws -> RemoteResourceInfo {
    try await withCheckedThrowingContinuation { continuation in
      var resumed = false
      self.start { event in
        guard !resumed else { return }
        switch event {
        case .value(let value):
          resumed = true
          continuation.resume(returning: value)
        case .failed(let error):
          resumed = true
          continuation.resume(throwing: error)
        case .completed, .interrupted:
          resumed = true
          continuation.resume(throwing: DownloadError.noHttpHeadersInResponse)
        }
      }
    }
  }
}
