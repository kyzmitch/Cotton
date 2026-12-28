import Alamofire
import CottonNetworking
import Foundation
import ReactiveSwift
import Testing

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

final class ProbeURLProtocol: URLProtocol {
  nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
  nonisolated(unsafe) static var methods: [String] = []

  override class func canInit(with request: URLRequest) -> Bool {
    true
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    request
  }

  override func startLoading() {
    if let method = request.httpMethod {
      Self.methods.append(method)
    }
    guard let handler = Self.handler else {
      client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }
    do {
      let (response, data) = try handler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }

  override func stopLoading() {}
}

@Suite(.serialized)
struct SizeProbeFindingsTests {
  private func makeSession() -> Session {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [ProbeURLProtocol.self]
    return Session(configuration: configuration, redirectHandler: HTTPOnlyDownloadRedirectHandler())
  }

  @Test func rangeGetWithStandardContentLengthReturnsTotalNotOneByte() async throws {
    let url = try testURL("https://cdn.example/a.mp4")
    ProbeURLProtocol.methods = []
    ProbeURLProtocol.handler = { request in
      if request.httpMethod == "HEAD" {
        let response = try httpResponse(url: url, statusCode: 405, headerFields: [:])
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
    let info = try await fetchRemoteResourceInfo(url: url, session: session).singleValue()
    print("PROBE_RANGE_RESULT contentLength=\(String(describing: info.contentLength))")
    #expect(info.contentLength == 1_048_576)
  }

  @Test func headWithoutContentLengthFallsBackToRangeGet() async throws {
    let url = try testURL("https://cdn.example/a.mp4")
    ProbeURLProtocol.methods = []
    ProbeURLProtocol.handler = { request in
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
    let info = try await fetchRemoteResourceInfo(url: url, session: session).singleValue()
    print("PROBE_HEAD_NO_LENGTH methods=\(ProbeURLProtocol.methods) contentLength=\(String(describing: info.contentLength))")
    #expect(ProbeURLProtocol.methods.contains("GET"))
    #expect(info.contentLength == 1_048_576)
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
