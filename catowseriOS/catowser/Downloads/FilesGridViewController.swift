//
//  FilesGridViewController.swift
//  catowser
//
//  Created by Andrei Ermoshin on 03/04/2019.
//  Copyright © 2019 Cotton/Catowser Andrei Ermoshin. All rights reserved.
//

import UIKit
import CoreBrowser
// needed for `Downloadable`
import CottonNetworking
import CottonPlugins
import CottonUseCases
import FeatureFlags
import FeatureFlagsKit

@MainActor
protocol FilesGridPresenter: AnyObject {
    func reloadWith(source: TagsSiteDataSource, completion: (() -> Void)?)
    func clearFiles()
}

@MainActor
protocol FileDownloadViewDelegate: AnyObject {
    func didRequestOpen(local url: URL, from sourceView: DownloadButtonCellView)
    func didRequestPlayOfflineHLS(at packageURL: URL, from sourceView: DownloadButtonCellView)
    func didRequestDeleteOfflineHLS(at packageURL: URL, from sourceView: DownloadButtonCellView)
    func didEncounterInsufficientSpace(_ error: InsufficientSpaceError, lowerQualityWouldFit: Bool)
}

final class FilesGridViewController: UITableViewController, CollectionViewInterface {
    private var backLayer: CAGradientLayer?

    fileprivate var filesDataSource: TagsSiteDataSource?
    private var allowHLSInAppPlayback = true
    private var offlineHLSPackages: [OfflineHLSPackageRecord] = []

    override func viewDidLoad() {
        super.viewDidLoad()

        view.translatesAutoresizingMaskIntoConstraints = false
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.rowHeight = Sizes.rowHeight
        tableView.register(VideoDeniedInfoCell.self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: false)
        Task { await refreshDownloadPresentationSettings() }
        reloadOfflineHLSPackages()
        tableView.reloadData()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        backLayer?.removeFromSuperlayer()
        let backLayer: CAGradientLayer = .lightBackgroundGradientLayer(bounds: view.bounds, lightTop: false)
        self.backLayer = backLayer
        tableView.layer.insertSublayer(backLayer, at: 0)
    }
}

fileprivate extension FilesGridViewController {
    struct Sizes {
        static let margin = CGFloat(8)
        static let imageMargin = CGFloat(14)
        static let rowHeight = CGFloat(160)
        static let infoRowHeight = CGFloat(72)
    }

    enum VideoRow {
        case deniedInfo(serviceName: String)
        case allowedSource(DetectedVideoSource, listIndex: Int)
        case completedOfflinePackage(OfflineHLSPackageRecord)
    }

    func videoRows(from snapshot: VideoDownloadsSnapshot) -> [VideoRow] {
        var rows: [VideoRow] = snapshot.deniedServiceNames.map { .deniedInfo(serviceName: $0) }
        for (index, source) in snapshot.allowedSources.enumerated() {
            rows.append(.allowedSource(source, listIndex: index))
        }
        let unmatchedPackages = offlineHLSPackages.filter { record in
            !snapshot.allowedSources.contains { record.matchesSourceFileName($0.fileName) }
        }
        for record in unmatchedPackages {
            rows.append(.completedOfflinePackage(record))
        }
        return rows
    }

    func reloadOfflineHLSPackages() {
        offlineHLSPackages = VideoDownloadDependencies.completedOfflineHLSPackages()
    }

    func videoRow(at indexPath: IndexPath, in snapshot: VideoDownloadsSnapshot) -> VideoRow {
        videoRows(from: snapshot)[indexPath.row]
    }
}

// MARK: UITableViewDataSource

extension FilesGridViewController {
    override func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard let source = filesDataSource else {
            return 0
        }
        if case .videoDownloads(let snapshot) = source {
            return videoRows(from: snapshot).count
        }
        return source.itemsCount
    }

    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard let source = filesDataSource,
              case .videoDownloads(let snapshot) = source else {
            return Sizes.rowHeight
        }
        switch videoRow(at: indexPath, in: snapshot) {
        case .deniedInfo:
            return Sizes.infoRowHeight
        case .allowedSource, .completedOfflinePackage:
            return Sizes.rowHeight
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let source = filesDataSource else {
            return UITableViewCell()
        }

        switch source {
        case .instagram(let nodes):
            let cell = tableView.dequeueCell(for: indexPath, type: DownloadButtonCellView.self)
            configureInstagramCell(cell, node: nodes[indexPath.item], indexPath: indexPath, tableView: tableView)
            return cell
        case .videoDownloads(let snapshot):
            switch videoRow(at: indexPath, in: snapshot) {
            case .deniedInfo(let serviceName):
                let cell = tableView.dequeueCell(for: indexPath, type: VideoDeniedInfoCell.self)
                cell.configure(serviceName: serviceName)
                return cell
            case .allowedSource(let videoSource, let listIndex):
                let cell = tableView.dequeueCell(for: indexPath, type: DownloadButtonCellView.self)
                configureVideoCell(cell, source: videoSource, listIndex: listIndex, tableView: tableView)
                return cell
            case .completedOfflinePackage(let record):
                let cell = tableView.dequeueCell(for: indexPath, type: DownloadButtonCellView.self)
                configureOfflinePackageCell(cell, record: record, tableView: tableView)
                return cell
            }
        }
    }

    private func configureInstagramCell(
        _ cell: DownloadButtonCellView,
        node: InstagramVideoNode,
        indexPath: IndexPath,
        tableView: UITableView
    ) {
        cell.selectionStyle = .none
        configureDownloadCellLayout(cell, tableView: tableView)
        cell.delegate = self
        cell.viewModel = FileDownloadViewModel(with: node, name: node.fileDescription)
        cell.mediaFilePreviewURL = node.thumbnailUrl
    }

    private func configureVideoCell(
        _ cell: DownloadButtonCellView,
        source: DetectedVideoSource,
        listIndex: Int,
        tableView: UITableView
    ) {
        cell.selectionStyle = .none
        configureDownloadCellLayout(cell, tableView: tableView)
        cell.delegate = self
        let presentation = source.rowPresentation(listIndex: listIndex, allowHLSInAppPlayback: allowHLSInAppPlayback)
        let rowViewModel: VideoDownloadRowViewModel? = presentation.isDownloadable
            ? VideoDownloadRowViewModel(source: source, presentationTitle: presentation.title)
            : nil
        cell.configureDetectedVideoSource(
            source,
            listIndex: listIndex,
            rowViewModel: rowViewModel,
            allowHLSInAppPlayback: allowHLSInAppPlayback
        )
    }

    private func configureOfflinePackageCell(
        _ cell: DownloadButtonCellView,
        record: OfflineHLSPackageRecord,
        tableView: UITableView
    ) {
        cell.selectionStyle = .none
        configureDownloadCellLayout(cell, tableView: tableView)
        cell.delegate = self
        cell.configureCompletedOfflineHLSPackage(
            title: record.assetTitle,
            packageURL: record.resolvedURL(),
            sizeBytes: record.sizeBytes
        )
    }

    private func refreshDownloadPresentationSettings() async {
        allowHLSInAppPlayback = await FeatureManager.shared.boolValue(of: .allowHLSInAppPlayback)
        reloadOfflineHLSPackages()
        tableView.reloadData()
    }

    private func configureDownloadCellLayout(_ cell: DownloadButtonCellView, tableView: UITableView) {
        let tableW = tableView.bounds.width - Sizes.margin * 2 - Sizes.imageMargin * 2
        var desiredLabelW = tableW - cell.previewImageView.center.x
        desiredLabelW -= cell.previewImageView.bounds.width / 2 - cell.downloadButton.bounds.width
        cell.titleLabel.preferredMaxLayoutWidth = desiredLabelW
    }
}

// MARK: Files Greed Presenter

extension FilesGridViewController: FilesGridPresenter {
    func clearFiles() {
        filesDataSource = nil
        tableView.reloadData()
    }

    func reloadWith(source: TagsSiteDataSource, completion: (() -> Void)? = nil) {
        filesDataSource = source
        reloadOfflineHLSPackages()

        if let afterReloadClosure = completion {
            tableView.reloadData(afterReloadClosure)
        } else {
            tableView.reloadData()
        }
    }
}

// MARK: - File Download View Delegate

extension FilesGridViewController: FileDownloadViewDelegate {
    func didRequestOpen(local url: URL, from sourceView: DownloadButtonCellView) {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        activity.title = NSLocalizedString("ttl_video_share", comment: "Share video")

        if let popoverPresenter = activity.popoverPresentationController {
            popoverPresenter.permittedArrowDirections = .any
            // frame of button view can be used, because no transformations for it
            let btnFrame = sourceView.downloadButton.frame
            popoverPresenter.sourceRect = btnFrame
            popoverPresenter.sourceView = sourceView
        }
        // TODO: move to coordinator
        present(activity, animated: true)
    }

    func didRequestPlayOfflineHLS(at packageURL: URL, from sourceView: DownloadButtonCellView) {
        let player = OfflineHLSPlayerViewController(packageURL: packageURL)
        present(player, animated: true)
    }

    func didRequestDeleteOfflineHLS(at packageURL: URL, from sourceView: DownloadButtonCellView) {
        let title = NSLocalizedString("ttl_delete_offline_hls", comment: "Delete offline HLS title")
        let message = NSLocalizedString("msg_delete_offline_hls", comment: "Delete offline HLS message")
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("ttl_common_cancel", comment: "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(
            title: NSLocalizedString("btn_delete_offline_hls", comment: "Delete"),
            style: .destructive
        ) { [weak self] _ in
            do {
                try VideoDownloadDependencies.deleteOfflineHLSPackage.execute(packageURL: packageURL)
                sourceView.rowViewModel?.fileDownloadViewModel.resetToInitialState()
                self?.reloadOfflineHLSPackages()
                self?.tableView.reloadData()
            } catch {
                let errorAlert = UIAlertController(
                    title: NSLocalizedString("ttl_delete_offline_hls_failed", comment: "Delete failed"),
                    message: error.localizedDescription,
                    preferredStyle: .alert
                )
                errorAlert.addAction(UIAlertAction(title: NSLocalizedString("btn_ok", comment: "OK"), style: .default))
                self?.present(errorAlert, animated: true)
            }
        })
        present(alert, animated: true)
    }

    func didEncounterInsufficientSpace(_ error: InsufficientSpaceError, lowerQualityWouldFit: Bool) {
        presentInsufficientSpaceAlert(error, lowerQualityWouldFit: lowerQualityWouldFit)
    }

    private func presentInsufficientSpaceAlert(_ error: InsufficientSpaceError, lowerQualityWouldFit: Bool) {
        Task {
            let askQualityEnabled = await FeatureManager.shared.boolValue(of: .askVideoQuality)
            let copy = InsufficientSpacePresentation.alertCopy(
                for: error,
                idiom: UIDevice.current.userInterfaceIdiom,
                askQualityEnabled: askQualityEnabled,
                lowerQualityWouldFit: lowerQualityWouldFit
            )
            let alert = UIAlertController(title: copy.title, message: copy.message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(
                title: NSLocalizedString("btn_ok", comment: "OK"),
                style: .default
            ))
            present(alert, animated: true)
        }
    }
}

/// Declaring following properties here, because type and protocol are from different frameworks.
/// So, this place is neutral.
extension InstagramVideoNode: @retroactive Downloadable {
    public var url: URL {
        return videoUrl
    }

    public var hostname: String {
        return "instagram.com"
    }
}

// MARK: - Denied service info row

final class VideoDeniedInfoCell: UITableViewCell, ReusableItem {
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = .secondaryLabel
        return label
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        contentView.addSubview(messageLabel)
        NSLayoutConstraint.activate([
            messageLabel.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            messageLabel.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            messageLabel.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor),
            messageLabel.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(serviceName: String) {
        let format = NSLocalizedString("msg_downloads_denied_service", comment: "Denied downloads info message")
        messageLabel.text = String(format: format, serviceName)
    }
}
