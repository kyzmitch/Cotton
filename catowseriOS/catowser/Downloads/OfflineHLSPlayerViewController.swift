//
//  OfflineHLSPlayerViewController.swift
//  catowser
//

import AVKit
import UIKit

@MainActor
final class OfflineHLSPlayerViewController: UIViewController {
    private let packageURL: URL
    private var playerViewController: AVPlayerViewController?

    init(packageURL: URL) {
        self.packageURL = packageURL
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard FileManager.default.fileExists(atPath: packageURL.path) else {
            presentMissingPackageAlert()
            return
        }
        let asset = AVURLAsset(url: packageURL)
        let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        let controller = AVPlayerViewController()
        controller.player = player
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(controller)
        view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: view.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        controller.didMove(toParent: self)
        playerViewController = controller
        player.play()
    }

    private func presentMissingPackageAlert() {
        let title = NSLocalizedString("ttl_hls_package_missing", comment: "Offline HLS missing title")
        let message = NSLocalizedString("msg_hls_package_missing", comment: "Offline HLS missing message")
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(
            title: NSLocalizedString("btn_ok", comment: "OK"),
            style: .default
        ) { [weak self] _ in
            self?.dismiss(animated: true)
        })
        present(alert, animated: true)
    }
}