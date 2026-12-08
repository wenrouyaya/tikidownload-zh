import SwiftUI
import UserNotifications
import UIKit

final class TikiDownloadAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BuzzUploads.shared.connect()
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        if identifier == BuzzUploads.identifier {
            BuzzUploads.shared.backgroundCompletion = completionHandler
            BuzzUploads.shared.connect()
        } else { completionHandler() }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Mostrar el aviso también cuando TikiDownload está en primer plano.
        completionHandler([.banner, .list, .sound, .badge])
    }
}

@main
struct TikiDownloadApp: App {
    @UIApplicationDelegateAdaptor(TikiDownloadAppDelegate.self) private var appDelegate
    @StateObject private var manager = DownloadManager()
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(manager)
                .environmentObject(settings)
                .preferredColorScheme(settings.colorScheme)
        }
    }
}
