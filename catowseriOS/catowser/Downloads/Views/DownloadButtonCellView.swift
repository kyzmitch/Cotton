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
            case .tryBuiltIn:
                progressView.isHidden = false
                downloadButton.isEnabled = true
            }
            downloadButton.setTitle(bs.title, for: .normal)
        }
    }

    var rowViewModel: VideoDownloadRowViewModel? {
        didSet {
            rowViewModel?.onPresentationUpdate = { [weak self] in
                self?.applyRowPresentationUpdate()
            }
            viewModel = rowViewModel?.fileDownloadViewModel
            rowViewModel?.beginQualityProbeIfNeeded()
            rowViewModel?.configureDownloadButton(downloadButton)
        }
    }

    var viewModel: FileDownloadViewModel? {
        didSet {
            guard let vm = viewModel else {
                return
            }
            vm.delegate = self
            titleLabel.text = vm.labelText
            applyDownloadState(vm.downloadState)

            downloadStateDisposable?.dispose()
            downloadStateDisposable = vm.downloadStateSignal
                .observe(on: UIScheduler())
                .observeValues { [weak self] state in
                    self?.applyDownloadState(state)
                    if case .insufficientSpace(let info) = state {
                        self?.applyInsufficientSpaceLine(info)
                    }
                }
            resourceSizeDisposable?.dispose()
            resourceSizeDisposable = vm.resourceSizeSignal
                .observe(on: UIScheduler())
                .observeValues { [weak self] bytesCount in
                    guard self?.completedOfflineHLSPackageURL == nil else { return }
                    self?.applyResourceSizeLabel(bytesCount)
                }
        }
    }

    private var completedOfflineHLSPackageURL: URL?
    private var trackedVideoKind: DetectedVideoSource.Kind?
    private var deleteOfflineButton: UIButton?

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
        rowViewModel = nil
        viewModel = nil
        mediaFilePreviewURL = nil
        completedOfflineHLSPackageURL = nil
        trackedVideoKind = nil
        downloadStateDisposable?.dispose()
        resourceSizeDisposable?.dispose()
        downloadButton.isEnabled = true
        downloadButton.menu = nil
        downloadButton.showsMenuAsPrimaryAction = false
        deleteOfflineButton?.removeFromSuperview()
        deleteOfflineButton = nil
        progressView.isHidden = false
    }

    func configureDetectedVideoSource(
        _ source: DetectedVideoSource,
        listIndex: Int,
        rowViewModel preparedRowViewModel: VideoDownloadRowViewModel? = nil,
        allowHLSInAppPlayback: Bool = true
    ) {
        trackedVideoKind = source.kind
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
            rowViewModel = nil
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

        rowViewModel = preparedRowViewModel ?? VideoDownloadRowViewModel(
            source: source,
            presentationTitle: presentation.title
        )
        applyRowPresentationUpdate()
    }

    func configureCompletedOfflineHLSPackage(title: String, packageURL: URL, sizeBytes: Int64) {
        trackedVideoKind = .hls
        rowViewModel = nil
        viewModel = nil
        titleLabel.text = title
        let badge = NSLocalizedString("txt_kind_hls", comment: "Video kind badge")
        let inAppLabel = NSLocalizedString("txt_plays_in_cotton_only", comment: "HLS plays only in Cotton")
        fileNameLabel.text = "\(badge) · \(inAppLabel)"
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        resourceSizeLabel.text = formatter.string(fromByteCount: sizeBytes)
        mediaFilePreviewURL = nil
        completedOfflineHLSPackageURL = packageURL
        applyOfflineHLSFinishedState(packageURL)
    }

    private func applyRowPresentationUpdate() {
        guard let rowViewModel, trackedVideoKind == .hls else { return }
        if completedOfflineHLSPackageURL != nil {
            return
        }
        if case .error = rowViewModel.fileDownloadViewModel.downloadState {
            return
        }
        if case .errorOfferingBuiltInRetry = rowViewModel.fileDownloadViewModel.downloadState {
            return
        }
        let badge = NSLocalizedString("txt_kind_hls", comment: "Video kind badge")
        let inAppLabel = NSLocalizedString("txt_plays_in_cotton_only", comment: "HLS plays only in Cotton")
        if let rangeText = rowViewModel.qualityRangeSubtitle(kindLabel: badge) {
            resourceSizeLabel.text = "\(inAppLabel) · \(rangeText)"
        }
        rowViewModel.configureDownloadButton(downloadButton)
    }

    private func applyDownloadState(_ state: DownloadState) {
        switch state {
        case .initial:
            completedOfflineHLSPackageURL = nil
            hideDeleteOfflineButton()
            buttonState = .canDownload
            rowViewModel?.configureDownloadButton(downloadButton)
        case .started:
            buttonState = .downloading
        case .`in`(let progress):
            progressView.progress = Float(progress)
        case .finished(let url):
            if url.isOfflineHLSPackage {
                completedOfflineHLSPackageURL = url
                applyOfflineHLSFinishedState(url)
            } else {
                completedOfflineHLSPackageURL = nil
                hideDeleteOfflineButton()
                buttonState = .downloaded(url)
            }
        case .insufficientSpace:
            buttonState = .canDownload
            progressView.isHidden = false
            rowViewModel?.configureDownloadButton(downloadButton)
        case .error(let error):
            buttonState = .canDownload
            applyDownloadFailure(error)
            rowViewModel?.configureDownloadButton(downloadButton)
        case .errorOfferingBuiltInRetry(let error):
            buttonState = .tryBuiltIn
            applyDownloadFailure(error)
            downloadButton.menu = nil
            downloadButton.showsMenuAsPrimaryAction = false
        }
    }

    private func applyDownloadFailure(_ error: DownloadError) {
        progressView.isHidden = false
        resourceSizeLabel.text = DownloadFailurePresentation.rowMessage(for: error)
    }

    private func applyOfflineHLSFinishedState(_ url: URL) {
        progressView.isHidden = true
        downloadButton.isEnabled = true
        downloadButton.menu = nil
        downloadButton.showsMenuAsPrimaryAction = false
        downloadButton.setTitle(
            NSLocalizedString("btn_play_offline_hls", comment: "Play offline HLS download"),
            for: .normal
        )
        showDeleteOfflineButton()
    }

    private func showDeleteOfflineButton() {
        if deleteOfflineButton == nil {
            let button = UIButton(type: .system)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.setTitle(
                NSLocalizedString("btn_delete_offline_hls", comment: "Delete offline HLS download"),
                for: .normal
            )
            button.addTarget(self, action: .deleteOfflineHLSPressed, for: .touchUpInside)
            contentView.addSubview(button)
            NSLayoutConstraint.activate([
                button.trailingAnchor.constraint(equalTo: downloadButton.trailingAnchor),
                button.topAnchor.constraint(equalTo: downloadButton.bottomAnchor, constant: 4)
            ])
            deleteOfflineButton = button
        }
        deleteOfflineButton?.isHidden = false
    }

    private func hideDeleteOfflineButton() {
        deleteOfflineButton?.isHidden = true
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
        case tryBuiltIn

        var title: String {
            switch self {
            case .canDownload:
                return NSLocalizedString("btn_start_download", comment: "Can start download title")
            case .downloading:
                return NSLocalizedString("btn_downloading", comment: "Button title when download is in progress")
            case .downloaded:
                return NSLocalizedString("btn_downloaded", comment: "Can open or share file")
            case .tryBuiltIn:
                return NSLocalizedString("btn_try_builtin_hls", comment: "Retry failed Apple HLS download with the built-in engine")
            }
        }
    }
}

private extension URL {
    var isOfflineHLSPackage: Bool {
        pathExtension == "movpkg" || lastPathComponent.hasSuffix(".movpkg")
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
        if let packageURL = completedOfflineHLSPackageURL {
            delegate?.didRequestPlayOfflineHLS(at: packageURL, from: self)
            return
        }
        switch buttonState {
        case .canDownload:
            if let rowViewModel {
                rowViewModel.handlePrimaryDownloadTap()
            } else {
                viewModel?.download()
            }
        case .tryBuiltIn:
            viewModel?.retryWithBuiltInDownloader()
        case .downloaded(let url):
            delegate?.didRequestOpen(local: url, from: self)
        default:
            break
        }
    }

    @objc func deleteOfflineHLSPressed() {
        guard let packageURL = completedOfflineHLSPackageURL else { return }
        delegate?.didRequestDeleteOfflineHLS(at: packageURL, from: self)
    }
}

fileprivate extension Selector {
    static let downloadPressed = #selector(DownloadButtonCellView.downloadButtonPressed)
    static let deleteOfflineHLSPressed = #selector(DownloadButtonCellView.deleteOfflineHLSPressed)
}

enum DownloadFailurePresentation {
    static func rowMessage(for error: DownloadError) -> String {
        error.localizedDescription
    }
}
