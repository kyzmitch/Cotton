//
//  HLSMuxJSTransmuxer.swift
//  CottonNetworking
//

import Foundation
import JavaScriptCore

public protocol HLSTransportStreamTransmuxing: Sendable {
  func transmux(segments: [Data]) throws -> Data
}

public struct HLSMuxJSTransmuxer: HLSTransportStreamTransmuxing {
  public init() {}

  public func transmux(segments: [Data]) throws -> Data {
    guard let context = JSContext() else {
      throw DownloadError.hlsAssemblyUnsupported
    }
    context.exceptionHandler = { _, exception in
      _ = exception
    }
    context.evaluateScript("var window = this; var self = this;")
    let muxSource = try loadMuxJS()
    context.evaluateScript(muxSource)
    if context.exception != nil {
      throw DownloadError.hlsAssemblyUnsupported
    }
    context.evaluateScript(Self.wrapperSource)
    guard let transmux = context.objectForKeyedSubscript("cottonTransmuxSegments") else {
      throw DownloadError.hlsAssemblyUnsupported
    }
    let base64Segments = segments.map { $0.base64EncodedString() }
    guard let result = transmux.call(withArguments: [base64Segments]),
      context.exception == nil,
      let encoded = result.toString(),
      encoded != "undefined",
      let data = Data(base64Encoded: encoded),
      !data.isEmpty
    else {
      throw DownloadError.hlsAssemblyUnsupported
    }
    return data
  }

  private func loadMuxJS() throws -> String {
    let bundles = [Bundle.module, Bundle(for: BundleToken.self)]
    for bundle in bundles {
      if let url = bundle.url(forResource: "mux", withExtension: "js", subdirectory: "muxjs")
        ?? bundle.url(forResource: "mux", withExtension: "js") {
        return try String(contentsOf: url, encoding: .utf8)
      }
    }
    throw DownloadError.networkError("vendored mux.js is missing")
  }

  private static let wrapperSource = """
    function cottonDecodeBase64(b64) {
      var binary = '';
      if (typeof atob === 'function') {
        binary = atob(b64);
      } else {
        var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=';
        var str = String(b64).replace(/=+$/, '');
        for (var bc = 0, bs, buffer, idx = 0; (buffer = str.charAt(idx++)); ~buffer && (bs = bc % 4 ? bs * 64 + buffer : buffer, bc++ % 4)
          ? binary += String.fromCharCode(255 & bs >> (-2 * bc & 6)) : 0) {
          buffer = chars.indexOf(buffer);
        }
      }
      var len = binary.length;
      var bytes = new Uint8Array(len);
      for (var i = 0; i < len; i++) { bytes[i] = binary.charCodeAt(i); }
      return bytes;
    }
    function cottonEncodeBase64(bytes) {
      var binary = '';
      var chunk = 0x8000;
      for (var i = 0; i < bytes.length; i += chunk) {
        binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
      }
      if (typeof btoa === 'function') { return btoa(binary); }
      var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
      var output = '';
      for (var j = 0; j < binary.length; j += 3) {
        var a = binary.charCodeAt(j);
        var b = j + 1 < binary.length ? binary.charCodeAt(j + 1) : 0;
        var c = j + 2 < binary.length ? binary.charCodeAt(j + 2) : 0;
        var triple = (a << 16) | (b << 8) | c;
        output += chars[(triple >> 18) & 63] + chars[(triple >> 12) & 63]
          + (j + 1 < binary.length ? chars[(triple >> 6) & 63] : '=')
          + (j + 2 < binary.length ? chars[triple & 63] : '=');
      }
      return output;
    }
    function cottonTransmuxSegments(base64Segments) {
      if (typeof muxjs === 'undefined' || !muxjs.mp4 || !muxjs.mp4.Transmuxer) {
        throw new Error('mux.js Transmuxer unavailable');
      }
      var transmuxer = new muxjs.mp4.Transmuxer({ keepOriginalTimestamps: true });
      var initSegment = null;
      var parts = [];
      transmuxer.on('data', function (segment) {
        if (segment.initSegment) { initSegment = segment.initSegment; }
        if (segment.data) { parts.push(segment.data); }
      });
      for (var i = 0; i < base64Segments.length; i++) {
        transmuxer.push(cottonDecodeBase64(base64Segments[i]));
        transmuxer.flush();
      }
      if (!initSegment || parts.length === 0) {
        throw new Error('mux.js produced no MP4 output');
      }
      var total = initSegment.length;
      for (var p = 0; p < parts.length; p++) { total += parts[p].length; }
      var output = new Uint8Array(total);
      output.set(initSegment, 0);
      var offset = initSegment.length;
      for (var q = 0; q < parts.length; q++) {
        output.set(parts[q], offset);
        offset += parts[q].length;
      }
      return cottonEncodeBase64(output);
    }
    """
}

private final class BundleToken {}
