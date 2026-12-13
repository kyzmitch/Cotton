//
//  DownloadButtonCellView.swift
//  catowser
//
//  Created by Andrei Ermoshin on 24/04/2019.
//  Copyright © 2019 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import UIKit
import AlamofireImage
@preconcurrency import ReactiveSwift
import CoreBrowser
import CottonLogs
import CottonNetworking
import CottonPlugins

final class DownloadButtonCellView: UITableViewCell {
    fileprivate static let bytesInMegabyte: Int = 1048576 // 1024 * 1024

    /// Video preview
    @IBOutlet weak var previewImageView: UIImageView! {
        didSet {
            previewImageView.backgroundColor = .white
        }
    }

    @IBOutlet weak var progressView: UIProgressView!

    /// Button to initiate download
    @IBOutlet weak var downloadButton: UIButton! {
        didSet {
            downloadButton.addTarget(self, action: .downloadPressed, for: .touchUpInside)
        }
    }

    /// Video title label view
    @IBOutlet weak var titleLabel: UILabel!
    /// Displays filename, can't use title because it's too complicated for file name
    @IBOutlet weak var fileNameLabel: UILabel!
    /// Video size label view
    @IBOutlet weak var resourceSizeLabel: UILabel!

    var buttonState: DownloadButtonState? {
        didSet {
            guard let bs = buttonState else {
                return
            }
            switch bs {
            case .canDownload:
                progressView.progress = 0
                progressView.isHidden = false
                downloadButton.isEnabled = true
            case .downloading:
                downloadButton.isEnabled = false
            case .downloaded:
                progressView.isHidden = true
                downloadButton.isEnabled = true
            }
            downloadButton.setTitle(bs.title, for: .normal)
        }
    }

    var viewModel: FileDownloadViewModel? {
        didSet {
            guard let vm = viewModel else {
                return
            }
            vm.delegate = self
            titleLabel.text = vm.labelText
            setButtonState(toDownloadState: vm.downloadState)

            // subscribe to future changes
            downloadStateDisposable?.dispose()
            downloadStateDisposable = vm.downloadStateSignal
                .observe(on: UIScheduler())
                .observeValues { [weak self] state in
                    self?.setButtonState(toDownloadState: state)
                    if case .insufficientSpace(let info) = state {
                        self?.applyInsufficientSpaceLine(info)
                    }
                }
            resourceSizeDisposable?.dispose()
            resourceSizeDisposable = vm.resourceSizeSignal
                .observe(on: UIScheduler())
                .observeValues { [weak self] bytesCount in
                    self?.applyResourceSizeLabel(bytesCount)
                }
        }
    }

    var mediaFilePreviewURL: URL? {
        didSet {
            previewImageView.af.cancelImageRequest()
            if let url = mediaFilePreviewURL {
                previewImageView.af.setImage(withURL: url)
            } else {
                previewImageView.image = nil
            }
        }
    }

    weak var delegate: FileDownloadViewDelegate?

    private var downloadStateDisposable: Disposable?
    private var resourceSizeDisposable: Disposable?

    override func prepareForReuse() {
        super.prepareForReuse()
        viewModel = nil
        mediaFilePreviewURL = nil
        downloadStateDisposable?.dispose()
        resourceSizeDisposable?.dispose()
        downloadButton.isEnabled = true
        progressView.isHidden = false
    }

    func configureDetectedVideoSource(
        _ source: DetectedVideoSource,
        listIndex: Int,
        viewModel preparedViewModel: FileDownloadViewModel? = nil,
        allowHLSInAppPlayback: Bool = true
    ) {
        let presentation = source.rowPresentation(
            listIndex: listIndex,
            allowHLSInAppPlayback: allowHLSInAppPlayback
        )
        titleLabel.text = presentation.title

        let badge = NSLocalizedString(presentation.kindBadge, comment: "Video kind badge")
        if let duration = presentation.durationText, !duration.isEmpty {
            fileNameLabel.text = "\(badge) · \(duration)"
        } else {
            fileNameLabel.text = badge
        }
        mediaFilePreviewURL = source.posterURL

        guard presentation.isDownloadable else {
            viewModel = nil
            if let reasonKey = presentation.disabledReasonKey {
                resourceSizeLabel.text = NSLocalizedString(reasonKey, comment: "Video not downloadable reason")
            } else {
                resourceSizeLabel.text = nil
            }
            progressView.isHidden = true
            downloadButton.isEnabled = false
            downloadButton.setTitle(
                NSLocalizedString("txt_not_downloadable", comment: "Download button when source cannot be saved"),
                for: .normal
            )
            return
        }

        if let inAppKey = presentation.inAppOnlyLabelKey {
            resourceSizeLabel.text = NSLocalizedString(inAppKey, comment: "HLS plays only in Cotton")
        } else {
            resourceSizeLabel.text = nil
        }
        viewModel = preparedViewModel ?? FileDownloadViewModel(with: source, name: presentation.title)
    }

    private func setButtonState(toDownloadState state: DownloadState) {
        switch state {
        case .initial:
            self.buttonState = .canDownload
        case .started:
            self.buttonState = .downloading
        case .`in`(let progress):
            self.progressView.progress = Float(progress)
        case .finished(let url):
            self.buttonState = .downloaded(url)
        case .insufficientSpace:
            self.buttonState = .canDownload
            self.progressView.isHidden = false
        case .error:
            self.buttonState = .canDownload
        }
    }

    private func applyResourceSizeLabel(_ bytesCount: Int?) {
        guard let bytesCount else {
            resourceSizeLabel.text = nil
            return
        }
        let rounded = bytesCount / Self.bytesInMegabyte
        resourceSizeLabel.text = "\(Int(rounded)) mb"
    }

    private func applyInsufficientSpaceLine(_ info: InsufficientSpaceError) {
        resourceSizeLabel.text = InsufficientSpacePresentation.rowSummary(for: info)
    }

    deinit {
        downloadStateDisposable?.dispose()
        resourceSizeDisposable?.dispose()
    }

    enum DownloadButtonState {
        case canDownload
        case downloading
        case downloaded(URL)

        var title: String {
            switch self {
            case .canDownload:
                return NSLocalizedString("btn_start_download", comment: "Can start download title")
            case .downloading:
                return NSLocalizedString("btn_downloading", comment: "Button title when download is in progress")
            case .downloaded:
                return NSLocalizedString("btn_downloaded", comment: "Can open or share file")
            }
        }
    }
}

extension DownloadButtonCellView: ReusableItem {}

extension DownloadButtonCellView: FileDownloadDelegate {
    func didPressOpenFile(withLocal url: URL) {
        delegate?.didRequestOpen(local: url, from: self)
    }

    func didEncounterInsufficientSpace(_ error: InsufficientSpaceError, lowerQualityWouldFit: Bool) {
        delegate?.didEncounterInsufficientSpace(error, lowerQualityWouldFit: lowerQualityWouldFit)
    }
}

private extension DownloadButtonCellView {
    @objc func downloadButtonPressed() {
        switch buttonState {
        case .canDownload:
            if let vm = viewModel {
                vm.download()
            } else {
                // This code path was used only when there is more than one
                // video quality option (more than one download link for the same resource)
                // not it is not used
                delegate?.didPressDownload(callback: { [weak self] possibleViewModel in
                    guard let self = self else {
                        CottonLogger.downloads.warning("\(#function) - zomby self")
                        return
                    }
                    self.viewModel = possibleViewModel
                    guard let vm = self.viewModel else {
                        CottonLogger.downloads.warning("selected view model is nil")
                        return
                    }
                    vm.download()
                })
            }
        case .downloaded(let url):
            delegate?.didRequestOpen(local: url, from: self)
        default:
            break
        }
    }
}

fileprivate extension Selector {
    static let downloadPressed = #selector(DownloadButtonCellView.downloadButtonPressed)
}
