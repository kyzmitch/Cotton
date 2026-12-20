//
//  Downloadable.swift
//  CottonNetworking
//
//  Created by Andrei Ermoshin on 4/22/20.
//  Copyright © 2020 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import Foundation
import Alamofire
@preconcurrency import ReactiveSwift
#if canImport(CryptoKit)
import CryptoKit
#endif
import CottonBase

/// Represents a remote file which can be downloaded and stored locally
public protocol Downloadable {
  /// Remote address of a file
  var url: URL { get }
  /// Site name or domain name where the remote object is located
  var hostname: String { get }
  /// Kind of name of the remote file which is usually not very filesystem friendly
  var fileDescription: String { get }
  /**
   Local file name, must be the same for same file description and
   hostname to be able to not re-download same resource
   */
  var fileName: String { get }
  /// iOS sandbox specific option which prevents iCloud from backing up the local file
  var excludeFromBackup: Bool { get }
  /// Extra request headers (`Cookie`, `Referer`, `User-Agent`). Default is empty.
  var requestHeaders: [String: String] { get }
  /// Resolved media extension (`mp4`, …). Default `nil` keeps legacy directory destinations.
  var fileExtension: String? { get }
  /// Local file if this downloadable is already stored. Must be a protocol requirement
  /// so overrides (detected sources, configured downloads) dispatch through `Downloadable`.
  func fileAtDestination() -> URL?
}

/// Protocol extension adds default implementation
extension Downloadable {
  public var excludeFromBackup: Bool { true }

  public var requestHeaders: [String: String] { [:] }

  public var fileExtension: String? { nil }

  public var fileName: String {
    var md5Hasher = Insecure.MD5()
    let dataArray = fileDescription.utf8.map { UInt8($0) }
    md5Hasher.update(data: dataArray)
    let digest = md5Hasher.finalize()
    return "\(hostname)_\(digest.description)"
  }

  public func fileAtDestination() -> URL? {
    DownloadStorage.existingFinalLocation(for: self)
  }

  /// Finds a previously downloaded media file for this stem, trying each extension
  /// and HLS quality-variant suffixes. Instagram nodes keep using `fileAtDestination()`.
  public func existingDownloadedMediaFile(matchingExtensions extensions: [String]) -> URL? {
    var seen = Set<String>()
    var ordered: [String] = []
    for ext in extensions {
      let lowered = ext.lowercased()
      guard !lowered.isEmpty, seen.insert(lowered).inserted else { continue }
      ordered.append(lowered)
    }
    return DownloadStorage.existingFinalLocationMatchingMediaExtensions(
      stem: fileName,
      extensions: ordered
    )
  }

}

enum DownloadStorage {
  static func documentsDirectory() throws -> URL {
    let urls = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
    guard let documentsURL = urls.first else {
      throw DownloadError.noDocumentsDirectory
    }
    return documentsURL
  }

  static func finalLocation(for file: Downloadable) throws -> URL {
    let documentsURL = try documentsDirectory()
    let safeName = file.fileName.replacingOccurrences(of: " ", with: "_")
    if let ext = file.fileExtension, !ext.isEmpty {
      return documentsURL.appendingPathComponent("\(safeName).\(ext)")
    }
    return documentsURL.appendingPathComponent(safeName, isDirectory: true)
  }

  static func existingFinalLocation(for file: Downloadable) -> URL? {
    guard let finalURL = try? finalLocation(for: file) else { return nil }
    if file.fileExtension != nil {
      return FileManager.default.fileExists(atPath: finalURL.path) ? finalURL : nil
    }
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: finalURL.path, isDirectory: &isDirectory),
      isDirectory.boolValue else {
      return nil
    }
    return finalURL
  }

  static func existingFinalLocationMatchingMediaExtensions(stem: String, extensions: [String]) -> URL? {
    for ext in extensions {
      if let match = existingFinalLocationMatchingQualityVariants(stem: stem, fileExtension: ext) {
        return match
      }
    }
    return nil
  }

  static func existingFinalLocationMatchingQualityVariants(stem: String, fileExtension: String?) -> URL? {
    let safeStem = stem.replacingOccurrences(of: " ", with: "_")
    if let stemOnly = existingFinalLocationAtName(safeStem, fileExtension: fileExtension) {
      return stemOnly
    }
    for height in [2160, 1440, 1080, 720, 480, 360, 240] {
      if let match = existingFinalLocationAtName("\(safeStem)_\(height)p", fileExtension: fileExtension) {
        return match
      }
    }
    for kbps in [512, 384, 256, 192, 128, 96, 64] {
      if let match = existingFinalLocationAtName("\(safeStem)_\(kbps)k", fileExtension: fileExtension) {
        return match
      }
    }
    return nil
  }

  private static func existingFinalLocationAtName(_ name: String, fileExtension: String?) -> URL? {
    guard let documentsURL = try? documentsDirectory() else { return nil }
    let safeName = name.replacingOccurrences(of: " ", with: "_")
    if let ext = fileExtension, !ext.isEmpty {
      let fileURL = documentsURL.appendingPathComponent("\(safeName).\(ext)")
      return FileManager.default.fileExists(atPath: fileURL.path) ? fileURL : nil
    }
    let directoryURL = documentsURL.appendingPathComponent(safeName, isDirectory: true)
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory),
      isDirectory.boolValue else {
      return nil
    }
    return directoryURL
  }

  static func temporaryDownloadFile() throws -> URL {
    let base = FileManager.default.temporaryDirectory
      .appendingPathComponent("cotton-downloads", isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base.appendingPathComponent(UUID().uuidString, isDirectory: false)
  }
}

/// Progress model
public enum ProgressResponse<T> {
  case progress(Progress)
  case complete(T)
}

public typealias FileDownloadProducer = SignalProducer<ProgressResponse<URL>, DownloadError>

public func download(
  file: Downloadable,
  session: Session = DownloadSessionProvider.shared.session
) -> FileDownloadProducer {
  FileDownloadProducer { observer, _ in
    let tempURL: URL
    do {
      tempURL = try DownloadStorage.temporaryDownloadFile()
    } catch {
      observer.send(error: .noDocumentsDirectory)
      return
    }

    let headers = HTTPHeaders(file.requestHeaders)
    let destination: DownloadRequest.Destination = { _, _ in
      (tempURL, [.removePreviousFile])
    }

    session.download(file.url, method: .get, headers: headers, to: destination)
      .downloadProgress(queue: .main) { progress in
        observer.send(value: .progress(progress))
      }
      .response(queue: .main) { response in
        if let status = response.response?.statusCode, !(200 ... 299).contains(status) {
          try? FileManager.default.removeItem(at: tempURL)
          observer.send(error: .httpStatus(status))
          return
        }
        if let error = response.error {
          try? FileManager.default.removeItem(at: tempURL)
          if OutOfSpaceErrorMapping.isOutOfSpace(error) {
            observer.send(error: .outOfDiskSpace)
          } else {
            observer.send(error: DownloadError(networkError: error))
          }
          return
        }
        guard FileManager.default.fileExists(atPath: tempURL.path) else {
          observer.send(error: .noCorrectDownloadDestination)
          return
        }

        do {
          let finalURL = try finalizeDownload(tempFile: tempURL, file: file)
          var values = URLResourceValues()
          values.isExcludedFromBackup = file.excludeFromBackup
          var mutableFinal = finalURL
          try mutableFinal.setResourceValues(values)
          observer.send(value: .complete(finalURL))
          observer.sendCompleted()
        } catch let error as DownloadError {
          try? FileManager.default.removeItem(at: tempURL)
          observer.send(error: error)
        } catch {
          try? FileManager.default.removeItem(at: tempURL)
          if OutOfSpaceErrorMapping.isOutOfSpace(error) {
            observer.send(error: .outOfDiskSpace)
          } else {
            observer.send(error: DownloadError(networkError: error))
          }
        }
      }
  }
}

private func finalizeDownload(tempFile: URL, file: Downloadable) throws -> URL {
  let finalURL = try DownloadStorage.finalLocation(for: file)
  let parent = finalURL.deletingLastPathComponent()
  try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

  if file.fileExtension != nil {
    if FileManager.default.fileExists(atPath: finalURL.path) {
      try FileManager.default.removeItem(at: finalURL)
    }
    try FileManager.default.moveItem(at: tempFile, to: finalURL)
    return finalURL
  }

  if FileManager.default.fileExists(atPath: finalURL.path) {
    try FileManager.default.removeItem(at: finalURL)
  }
  try FileManager.default.createDirectory(at: finalURL, withIntermediateDirectories: true)
  let innerName = tempFile.lastPathComponent
  let innerDestination = finalURL.appendingPathComponent(innerName, isDirectory: false)
  try FileManager.default.moveItem(at: tempFile, to: innerDestination)
  return finalURL
}

public func fetchRemoteResourceInfo(
  url: URL,
  headers: [String: String] = [:],
  session: Session = DownloadSessionProvider.shared.session
) -> RemoteFileInfoProducer {
  RemoteFileInfoProducer { observer, _ in
    probeResource(
      url: url,
      method: Alamofire.HTTPMethod.head,
      headers: headers,
      session: session
    ) { result in
      switch result {
      case .success(let info) where info.contentLength != nil:
        observer.send(value: info)
        observer.sendCompleted()
      case .success, .failure:
        // Spec: HEAD failure or a HEAD response without Content-Length falls back to Range GET.
        probeWithRangeGET(url: url, headers: headers, session: session, observer: observer)
      }
    }
  }
}

private func probeWithRangeGET(
  url: URL,
  headers: [String: String],
  session: Session,
  observer: Signal<RemoteResourceInfo, DownloadError>.Observer
) {
  var merged = headers
  merged["Range"] = "bytes=0-0"
  probeResource(url: url, method: Alamofire.HTTPMethod.get, headers: merged, session: session) { result in
    switch result {
    case .success(let info):
      observer.send(value: info)
      observer.sendCompleted()
    case .failure(let error):
      if case .httpStatus(let code) = error, code == 404 || code == 403 {
        observer.send(error: error)
      } else {
        observer.send(value: RemoteResourceInfo(contentLength: nil, fileExtension: nil, httpStatus: nil))
        observer.sendCompleted()
      }
    }
  }
}

private func probeResource(
  url: URL,
  method: Alamofire.HTTPMethod,
  headers: [String: String],
  session: Session,
  completion: @escaping (Result<RemoteResourceInfo, DownloadError>) -> Void
) {
  let httpHeaders = HTTPHeaders(headers)
  session.request(url, method: method, headers: httpHeaders)
    .response { response in
      let status = response.response?.statusCode
      if let status, !(200 ... 299).contains(status) {
        completion(.failure(.httpStatus(status)))
        return
      }
      if let error = response.error {
        completion(.failure(DownloadError(networkError: error)))
        return
      }
      guard let httpResponse = response.response else {
        completion(.success(RemoteResourceInfo(contentLength: nil, fileExtension: nil, httpStatus: status)))
        return
      }

      let length = parseContentLength(from: httpResponse)
      let mime = httpResponse.value(forHTTPHeaderField: "Content-Type")
      let fileExtension = httpResponse.resolvedDownloadFileExtension(requestURL: url, mimeType: mime)
      completion(.success(RemoteResourceInfo(contentLength: length, fileExtension: fileExtension, httpStatus: status)))
    }
}

private func parseContentLength(from response: HTTPURLResponse) -> Int? {
  // A Range GET reports the slice length in Content-Length (often 1 for bytes=0-0).
  // The resource size is the total after "/" in Content-Range.
  if let range = response.value(forHTTPHeaderField: "Content-Range") {
    return parseTotalBytesFromContentRange(range)
  }
  if let contentLength = response.value(forHTTPHeaderField: "Content-Length"),
    let parsed = Int(contentLength, radix: 10) {
    return parsed
  }
  return nil
}

private func parseTotalBytesFromContentRange(_ header: String) -> Int? {
  // bytes 0-0/12345
  guard let slash = header.lastIndex(of: "/") else { return nil }
  let totalPart = header[header.index(after: slash)...]
  if totalPart == "*" { return nil }
  return Int(totalPart, radix: 10)
}
