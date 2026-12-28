//
//  HLSAES128Decryptor.swift
//  CottonNetworking
//

import CommonCrypto
import Foundation

extension Data {
  public static func hlsAES128InitializationVector(playlistIV: Data?, mediaSequence: Int) -> Data {
    if let playlistIV, playlistIV.count == 16 {
      return playlistIV
    }
    var iv = Data(repeating: 0, count: 16)
    var sequence = UInt64(mediaSequence).bigEndian
    Swift.withUnsafeBytes(of: &sequence) { buffer in
      iv.replaceSubrange(8..<16, with: buffer)
    }
    return iv
  }

  public func hlsAES128Decrypt(key: Data, iv: Data) throws -> Data {
    try hlsAES128Crypt(operation: CCOperation(kCCDecrypt), key: key, iv: iv, failure: "AES-128 decryption failed")
  }

  public func hlsAES128Encrypt(key: Data, iv: Data) throws -> Data {
    try hlsAES128Crypt(operation: CCOperation(kCCEncrypt), key: key, iv: iv, failure: "AES-128 encryption failed")
  }

  private func hlsAES128Crypt(operation: CCOperation, key: Data, iv: Data, failure: String) throws -> Data {
    guard key.count == kCCKeySizeAES128, iv.count == kCCBlockSizeAES128 else {
      throw DownloadError.networkError("AES-128 key or IV has the wrong length")
    }
    var output = Data(count: count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = output.withUnsafeMutableBytes { outputBytes in
      withUnsafeBytes { dataBytes in
        key.withUnsafeBytes { keyBytes in
          iv.withUnsafeBytes { ivBytes in
            CCCrypt(
              operation,
              CCAlgorithm(kCCAlgorithmAES),
              CCOptions(kCCOptionPKCS7Padding),
              keyBytes.baseAddress,
              key.count,
              ivBytes.baseAddress,
              dataBytes.baseAddress,
              count,
              outputBytes.baseAddress,
              outputBytes.count,
              &outputLength
            )
          }
        }
      }
    }
    guard status == kCCSuccess else {
      throw DownloadError.networkError(failure)
    }
    output.count = outputLength
    return output
  }
}
