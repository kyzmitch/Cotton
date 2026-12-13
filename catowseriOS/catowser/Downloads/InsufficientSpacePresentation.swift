//
//  InsufficientSpacePresentation.swift
//  catowser
//

import CottonNetworking
import UIKit

enum InsufficientSpacePresentation {
    struct AlertCopy: Equatable {
        let title: String
        let message: String
    }

    static func alertCopy(
        for error: InsufficientSpaceError,
        idiom: UIUserInterfaceIdiom,
        askQualityEnabled: Bool,
        lowerQualityWouldFit: Bool
    ) -> AlertCopy {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let needed = formatter.string(fromByteCount: error.requiredBytes)
        let available = formatter.string(fromByteCount: error.availableBytes)
        let toFree = formatter.string(fromByteCount: error.bytesToFree)
        let storagePath = idiom == .pad
            ? NSLocalizedString("txt_ipad_storage_path", comment: "iPad storage settings path")
            : NSLocalizedString("txt_iphone_storage_path", comment: "iPhone storage settings path")

        let title = NSLocalizedString("ttl_insufficient_storage", comment: "Insufficient storage alert title")
        let format = NSLocalizedString("msg_insufficient_storage", comment: "Insufficient storage alert body")
        var message = String(format: format, needed, available, toFree, storagePath)

        if !askQualityEnabled && lowerQualityWouldFit {
            let hint = NSLocalizedString(
                "msg_insufficient_storage_lower_quality_hint",
                comment: "Hint to pick a lower quality after insufficient storage"
            )
            message += "\n\n" + hint
        }

        return AlertCopy(title: title, message: message)
    }

    static func rowSummary(for error: InsufficientSpaceError) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let needed = formatter.string(fromByteCount: error.requiredBytes)
        let available = formatter.string(fromByteCount: error.availableBytes)
        let format = NSLocalizedString("txt_insufficient_space_row", comment: "Insufficient space row summary")
        return String(format: format, needed, available)
    }
}