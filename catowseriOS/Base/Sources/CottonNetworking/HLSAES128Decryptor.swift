//
//  HLSAES128Decryptor.swift
//  CottonNetworking
//

import CommonCrypto
import Foundation

public enum HLSAES128Decryptor {
  public static func initializationVector(playlistIV: Data?, mediaSequence: Int) -> Data {
    if let playlistIV, playlistIV.count == 16 {
      return playlistIV
    }
    var iv = Data(repeating: 0, count: 16)
    var sequence = UInt64(mediaSequence).bigEndian
    withUnsafeBytes(of: &sequence) { buffer in
      iv.replaceSubrange(8..<16, with: buffer)
    }
    return iv
  }

  public static func decrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
    guard key.count == kCCKeySizeAES128, iv.count == kCCBlockSizeAES128 else {
      throw DownloadError.networkError("AES-128 key or IV has the wrong length")
    }
    var output = Data(count: data.count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = output.withUnsafeMutableBytes { outputBytes in
      data.withUnsafeBytes { dataBytes in
        key.withUnsafeBytes { keyBytes in
          iv.withUnsafeBytes { ivBytes in
            CCCrypt(
              CCOperation(kCCDecrypt),
              CCAlgorithm(kCCAlgorithmAES),
              CCOptions(kCCOptionPKCS7Padding),
              keyBytes.baseAddress,
              key.count,
              ivBytes.baseAddress,
              dataBytes.baseAddress,
              data.count,
              outputBytes.baseAddress,
              outputBytes.count,
              &outputLength
            )
          }
        }
      }
    }
    guard status == kCCSuccess else {
      throw DownloadError.networkError("AES-128 decryption failed")
    }
    output.count = outputLength
    return output
  }

  public static func encrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
    guard key.count == kCCKeySizeAES128, iv.count == kCCBlockSizeAES128 else {
      throw DownloadError.networkError("AES-128 key or IV has the wrong length")
    }
    var output = Data(count: data.count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = output.withUnsafeMutableBytes { outputBytes in
      data.withUnsafeBytes { dataBytes in
        key.withUnsafeBytes { keyBytes in
          iv.withUnsafeBytes { ivBytes in
            CCCrypt(
              CCOperation(kCCEncrypt),
              CCAlgorithm(kCCAlgorithmAES),
              CCOptions(kCCOptionPKCS7Padding),
              keyBytes.baseAddress,
              key.count,
              ivBytes.baseAddress,
              dataBytes.baseAddress,
              data.count,
              outputBytes.baseAddress,
              outputBytes.count,
              &outputLength
            )
          }
        }
      }
    }
    guard status == kCCSuccess else {
      throw DownloadError.networkError("AES-128 encryption failed")
    }
    output.count = outputLength
    return output
  }
}
