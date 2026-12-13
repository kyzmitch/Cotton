//
//  InsufficientSpacePresentationTests.swift
//  CottonAppTests
//

import CottonNetworking
import Testing
@testable import Cotton

@Suite
struct InsufficientSpacePresentationTests {
    private let error = InsufficientSpaceError(
        requiredBytes: 700_000_000,
        availableBytes: 280_000_000,
        reserveBytes: 100_000_000
    )

    @Test func alertIncludesStoragePathOnPhone() {
        let copy = InsufficientSpacePresentation.alertCopy(
            for: error,
            idiom: .phone,
            askQualityEnabled: true,
            lowerQualityWouldFit: false
        )
        #expect(copy.title == "Not enough storage")
        #expect(copy.message.contains("iPhone Storage"))
        #expect(!copy.message.contains("Touch and hold Download"))
    }

    @Test func lowerQualityHintWhenAskQualityOffAndLowerFits() {
        let copy = InsufficientSpacePresentation.alertCopy(
            for: error,
            idiom: .phone,
            askQualityEnabled: false,
            lowerQualityWouldFit: true
        )
        #expect(copy.message.contains("Touch and hold Download"))
    }

    @Test func rowSummaryMatchesNeedsAndFreePattern() {
        let summary = InsufficientSpacePresentation.rowSummary(for: error)
        #expect(summary.contains("·"))
    }
}