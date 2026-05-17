import AppKit
import Sparkle
import SwiftUI
import TelemetryDeck
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure no Dock icon (belt-and-suspenders alongside LSUIElement in Info.plist)
        NSApp.setActivationPolicy(.accessory)

        // Start accessing security-scoped custom download folder (if set)
        AppSettings.shared.startAccessingDownloadFolder()

        // Request notification permission
        NotificationManager.shared.requestPermission()
        UNUserNotificationCenter.current().delegate = self

        // Set up menu bar icon
        statusBarController = StatusBarController()

        // TelemetryDeck
        if let appID = Bundle.main.object(forInfoDictionaryKey: "TelemetryDeckAppID") as? String {
            let config = TelemetryDeck.Config(appID: appID)
            TelemetryDeck.initialize(config: config)
            TelemetryDeck.signal("app.launched",
                customUserID: LicenseManager.shared.telemetryUserID)
        }

        // Handle URL passed as a launch argument (for development testing only)
        if let urlString = CommandLine.arguments.dropFirst().first,
           let url = URL(string: urlString),
           url.scheme == "https" || url.scheme == "http" {
            Task { await URLRouter.route(url) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            Task { await URLRouter.route(url) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppSettings.shared.stopAccessingDownloadFolder()
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == "OPEN_FILE",
           let path = response.notification.request.content.userInfo["localURL"] as? String {
            NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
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

// MARK: - Settings Window

final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sidetrack Settings"
        window.center()
        let hostingController = NSHostingController(rootView: SettingsView())
        hostingController.sizingOptions = .preferredContentSize
        window.contentViewController = hostingController
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError() }
}
