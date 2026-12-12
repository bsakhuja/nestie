import CloudKit
import SwiftUI
import UIKit

/// Receives share invitations. SwiftUI apps get them through a scene
/// delegate, which has to be attached from the app delegate.
final class NestieAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = NestieSceneDelegate.self
        return configuration
    }
}

@MainActor
final class NestieSceneDelegate: NSObject, UIWindowSceneDelegate {
    /// App already running when the link is opened.
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        SyncService.shared.receive(cloudKitShareMetadata)
    }

    /// App launched by the link.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            SyncService.shared.receive(metadata)
        }
    }
}
