import AppKit
import Sparkle
import TelemetryDeck
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    private var handledURLDuringLaunch = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Start invisible; WindowPresenceCoordinator flips to .regular when a window opens.
        NSApp.setActivationPolicy(.accessory)

        // Start accessing security-scoped custom download folder (if set)
        AppSettings.shared.startAccessingDownloadFolder()

        // Request notification permission
        NotificationManager.shared.requestPermission()
        UNUserNotificationCenter.current().delegate = self

        // TelemetryDeck
        if let appID = Bundle.main.object(forInfoDictionaryKey: "TelemetryDeckAppID") as? String {
            let config = TelemetryDeck.Config(appID: appID)
            TelemetryDeck.initialize(config: config)
            TelemetryDeck.signal("app.launched",
                customUserID: LicenseManager.shared.telemetryUserID)
        }

        // Handle URL passed as a launch argument (for development testing only)
        let urlArgument = Self.urlArgument()
        if let url = urlArgument {
            handledURLDuringLaunch = true
            Task { await URLRouter.route(url) }
        }

        let context = LaunchContext.classify(NSAppleEventManager.shared().currentAppleEvent,
                                             hasURLArgument: urlArgument != nil)

        // One main-queue hop: application(_:open:) may land on either side of this
        // method, and a URL handoff must never surface the main window.
        DispatchQueue.main.async { [weak self] in
            guard let self, context == .normal, !self.handledURLDuringLaunch else { return }
            MainWindowController.shared.show()
        }
    }

    /// Opening the app from Finder, /Applications, or Alfred while it is already
    /// running sends a reopen event instead of launching a second instance.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainWindowController.shared.show()
        return true
    }

    /// Sidetrack keeps running with no windows — that is the whole point.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        handledURLDuringLaunch = true
        for url in urls {
            Task { await URLRouter.route(url) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppSettings.shared.stopAccessingDownloadFolder()
    }

    private static func urlArgument() -> URL? {
        guard let string = CommandLine.arguments.dropFirst().first,
              let url = URL(string: string),
              url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        switch response.notification.request.content.categoryIdentifier {
        case "DOWNLOAD_SUCCESS":
            if response.actionIdentifier == "OPEN_FILE",
               let path = response.notification.request.content.userInfo["localURL"] as? String {
                NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
            }
        case "PAYWALL":
            NotificationCenter.default.post(name: .showPaywall, object: nil)
        default:
            break
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
