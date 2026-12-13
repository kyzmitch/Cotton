import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct VideoQualityOptionTests {
  private func descriptor(
    index: Int,
    height: Double,
    peak: Double,
    average: Double? = nil,
    frameRate: Double? = nil,
    hasVideo: Bool = true,
    isIFrameOnly: Bool = false,
    isDecodable: Bool = true
  ) -> HLSVariantDescriptor {
    HLSVariantDescriptor(
      sourceVariantIndex: index,
      presentationWidth: height * 16 / 9,
      presentationHeight: height,
      peakBitRate: peak,
      averageBitRate: average,
      frameRate: frameRate,
      codecs: "avc1",
      hasVideo: hasVideo,
      isIFrameOnly: isIFrameOnly,
      isDecodable: isDecodable
    )
  }

  @Test func ordersHighestFirstAndEstimatesSize() {
    let variants = [
      descriptor(index: 0, height: 360, peak: 800_000, average: 700_000),
      descriptor(index: 1, height: 1080, peak: 5_000_000, average: 4_000_000),
      descriptor(index: 2, height: 720, peak: 2_500_000),
    ]
    let options = variants.videoQualityOptions(durationSeconds: 600)
    #expect(options.count == 3)
    #expect(options.map(\.resolution?.height) == [1080, 720, 360])
    #expect(options[1].estimatedBytes == Int64((2_500_000.0 * 600.0 / 8.0).rounded()))
    #expect(options[2].estimatedBytes == Int64((700_000.0 * 600.0 / 8.0).rounded()))
  }

  @Test func dropsAudioOnlyWhenVideoVariantsExist() {
    let variants = [
      descriptor(index: 0, height: 720, peak: 2_000_000),
      HLSVariantDescriptor(
        sourceVariantIndex: 1,
        presentationWidth: 0,
        presentationHeight: 0,
        peakBitRate: 128_000,
        hasVideo: false,
        isDecodable: true
      ),
    ]
    #expect(variants.videoQualityOptions(durationSeconds: nil).count == 1)
  }

  @Test func keepsAudioOnlyWhenNoVideoVariantsExist() {
    let variants = [
      HLSVariantDescriptor(
        sourceVariantIndex: 0,
        presentationWidth: 0,
        presentationHeight: 0,
        peakBitRate: 128_000,
        hasVideo: false,
        isDecodable: true
      ),
    ]
    #expect(variants.videoQualityOptions(durationSeconds: nil).count == 1)
  }

  @Test func mergesEqualHeightAndFrameRateKeepingHigherBandwidth() {
    let variants = [
      descriptor(index: 0, height: 720, peak: 2_000_000, frameRate: 30),
      descriptor(index: 1, height: 720, peak: 3_000_000, frameRate: 30),
    ]
    let options = variants.videoQualityOptions(durationSeconds: nil)
    #expect(options.count == 1)
    #expect(options[0].peakBitRate == 3_000_000)
    #expect(options[0].variantIndex == 1)
  }

  @Test func highestAndLowestSelection() {
    let variants = [
      descriptor(index: 0, height: 360, peak: 800_000),
      descriptor(index: 1, height: 1080, peak: 5_000_000),
    ]
    #expect(variants.option(matching: .highest, durationSeconds: nil)?.resolution?.height == 1080)
    #expect(variants.option(matching: .lowest, durationSeconds: nil)?.resolution?.height == 360)
  }
}