//
//  HLSFMP4Assembler.swift
//  CottonNetworking
//

import Foundation

extension URL {
  public func writeAssembledFMP4(initSegment: Data, mediaSegments: [Data]) throws {
    var output = Data()
    output.append(initSegment)
    for segment in mediaSegments {
      output.append(segment)
    }
    try FileManager.default.createDirectory(
      at: deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try output.write(to: self, options: .atomic)
  }
}

extension Data {
  public var looksLikeFMP4: Bool {
    (count >= 8 && self[4..<8] == Data("ftyp".utf8))
      || containsFMP4Box(type: "moof")
      || containsFMP4Box(type: "moov")
  }

  public func containsFMP4Box(type: String) -> Bool {
    let needle = Data(type.utf8)
    guard needle.count == 4, count >= 8 else { return false }
    var offset = 0
    while offset + 8 <= count {
      let size = Int(readUInt32(offset: offset))
      let boxType = self[(offset + 4)..<(offset + 8)]
      if boxType == needle {
        return true
      }
      if size < 8 {
        break
      }
      offset += size
    }
    return range(of: needle) != nil
  }

  private func readUInt32(offset: Int) -> UInt32 {
    self[offset..<(offset + 4)].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
  }
}
