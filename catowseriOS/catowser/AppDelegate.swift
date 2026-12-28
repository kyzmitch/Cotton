//
//  AppDelegate.swift
//  catowser
//
//  Created by admin on 11/06/2017.
//  Copyright © 2017 Cotton (former Catowser). All rights reserved.
//

import UIKit
import AlamofireImage
import Alamofire
import FeatureFlagsKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    /// Should be stored by strong reference, because it is the only owner of App coordinator
    private var appCoordinator: AppCoordinator?
    /// Plugins delegate proxy (used to be AppCoordinator, but now the init sequence is different)
    private var pluginsProxy: PluginsProxy?
    /// Scene window created by `SceneDelegate`; UI starts only after both this and the coordinator exist.
    private var sceneWindow: UIWindow?
    private var didStartCoordinator = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        // This is to fix favicon.ico for Instagram site, calling it once
        // https://github.com/Alamofire/AlamofireImage/
        // issues/378#issuecomment-537275604

        ImageResponseSerializer.addAcceptableImageContentTypes(["image/vnd.microsoft.icon", "application/octet-stream"])

        // Disable checks for SSL for favicons, but it doesn't work for some reason
        let config: URLSessionConfiguration = ImageDownloader.defaultURLSessionConfiguration()
        let serverTrustManager: ServerTrustManager = .init(
            allHostsMustBeEvaluated: false,
            evaluators: [:]
        )
        let session = Session(
            configuration: config,
            startRequestsImmediately: false,
            serverTrustManager: serverTrustManager
        )
        UIImageView.af.sharedImageDownloader = ImageDownloader(session: session)

        VideoDownloadDependencies.prepareOfflineHLSPackagesOnLaunch()

        return start()
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    func sceneDidConnect(window: UIWindow) {
        sceneWindow = window
        startCoordinatorIfReady()
    }
}

private extension AppDelegate {
    func start() -> Bool {
        Task { @MainActor in
            let pluginsProxy = PluginsProxy()
            let appStartInfo = await AppAssembler.shared.configure(
                baseDelegate: pluginsProxy,
                instagramDelegate: pluginsProxy
            )
            let coordinator = AppCoordinator(
                UIServiceRegistry.shared().vcFactory,
                FeatureManager.shared,
                UIServiceRegistry.shared(),
                pluginsProxy,
                appStartInfo
            )
            appCoordinator = coordinator
            self.pluginsProxy = pluginsProxy
            startCoordinatorIfReady()
        }
        return true
    }

    func startCoordinatorIfReady() {
        guard !didStartCoordinator, let sceneWindow, let appCoordinator else {
            return
        }
        didStartCoordinator = true
        appCoordinator.attach(window: sceneWindow)
        appCoordinator.start()
    }
}

extension UIApplication {
    /// Resigns the keyboard.
    ///
    /// Used for resigning the keyboard when pressing the cancel button in a searchbar
    /// based on [this](https://stackoverflow.com/a/58473985/3687284) solution.
    /// - Parameter force: set true to resign the keyboard.
    func endEditing(_ force: Bool) {
        let windowScene = connectedScenes.first as? UIWindowScene
        // or use `isKeyWindow`
        let window = windowScene?.windows.first
        window?.endEditing(force)
    }
}
