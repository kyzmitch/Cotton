//
//  HLSFMP4Assembler.swift
//  CottonNetworking
//

import Foundation

public enum HLSFMP4Assembler {
  public static func assemble(initSegment: Data, mediaSegments: [Data], to destination: URL) throws {
    var output = Data()
    output.append(initSegment)
    for segment in mediaSegments {
      output.append(segment)
    }
    try FileManager.default.createDirectory(
      at: destination.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try output.write(to: destination, options: .atomic)
  }

  public static func looksLikeFMP4(_ data: Data) -> Bool {
    (data.count >= 8 && data[4..<8] == Data("ftyp".utf8))
      || containsBox(data, type: "moof")
      || containsBox(data, type: "moov")
  }

  public static func containsBox(_ data: Data, type: String) -> Bool {
    let needle = Data(type.utf8)
    guard needle.count == 4, data.count >= 8 else { return false }
    var offset = 0
    while offset + 8 <= data.count {
      let size = Int(readUInt32(data, offset: offset))
      let boxType = data[(offset + 4)..<(offset + 8)]
      if boxType == needle {
        return true
      }
      if size < 8 {
        break
      }
      offset += size
    }
    return data.range(of: needle) != nil
  }

  private static func readUInt32(_ data: Data, offset: Int) -> UInt32 {
    data[offset..<(offset + 4)].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
  }
}
