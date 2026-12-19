//
//  HLSAudioVideoMuxing.swift
//  CottonNetworking
//

import AVFoundation
import Foundation

public protocol HLSAudioVideoMuxing: Sendable {
  func mux(videoFile: URL, audioFile: URL, outputFile: URL) async throws
}

public struct AVFoundationHLSAudioVideoMuxer: HLSAudioVideoMuxing {
  public init() {}

  public func mux(videoFile: URL, audioFile: URL, outputFile: URL) async throws {
    let videoAsset = AVURLAsset(url: videoFile)
    let audioAsset = AVURLAsset(url: audioFile)
    let videoTracks: [AVAssetTrack]
    let audioTracks: [AVAssetTrack]
    do {
      videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
      audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
    } catch {
      throw DownloadError.hlsAssemblyUnsupported
    }
    guard let videoTrack = videoTracks.first, let audioTrack = audioTracks.first else {
      throw DownloadError.hlsAssemblyUnsupported
    }
    let composition = AVMutableComposition()
    guard
      let compositionVideo = composition.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid
      ),
      let compositionAudio = composition.addMutableTrack(
        withMediaType: .audio,
        preferredTrackID: kCMPersistentTrackID_Invalid
      )
    else {
      throw DownloadError.hlsAssemblyUnsupported
    }
    let videoDuration: CMTime
    let audioDuration: CMTime
    do {
      videoDuration = try await videoAsset.load(.duration)
      audioDuration = try await audioAsset.load(.duration)
    } catch {
      throw DownloadError.hlsAssemblyUnsupported
    }
    let duration = CMTimeMinimum(videoDuration, audioDuration)
    let range = CMTimeRange(start: .zero, duration: duration)
    do {
      try compositionVideo.insertTimeRange(range, of: videoTrack, at: .zero)
      try compositionAudio.insertTimeRange(range, of: audioTrack, at: .zero)
    } catch {
      throw DownloadError.hlsAssemblyUnsupported
    }
    if FileManager.default.fileExists(atPath: outputFile.path) {
      try FileManager.default.removeItem(at: outputFile)
    }
    guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
      throw DownloadError.hlsAssemblyUnsupported
    }
    exporter.outputURL = outputFile
    exporter.outputFileType = .mp4
    await exporter.export()
    guard exporter.status == .completed, FileManager.default.fileExists(atPath: outputFile.path) else {
      throw DownloadError.hlsAssemblyUnsupported
    }
  }
}
