//
//  DownloadRedirectHandler.swift
//  CottonNetworking
//

import Foundation
import Alamofire

/// Refuses redirects whose target scheme is not `http` or `https`.
public final class HTTPOnlyDownloadRedirectHandler: RedirectHandler, @unchecked Sendable {
  public init() {}

  public func task(
    _ task: URLSessionTask,
    willBeRedirectedTo request: URLRequest,
    for response: HTTPURLResponse,
    completion: @escaping (URLRequest?) -> Void
  ) {
    guard let url = request.url,
      let scheme = url.scheme?.lowercased(),
      scheme == "http" || scheme == "https" else {
      completion(nil)
      return
    }
    completion(request)
  }
}