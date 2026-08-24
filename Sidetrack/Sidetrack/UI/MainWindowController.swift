import AppKit
import SwiftUI

/// The app's only persistent window. Sidetrack is an agent app: this window is
/// created once, hidden on close, and re-shown when the user opens the app again.
@MainActor
final class MainWindowController: NSWindowController {
    static let shared = MainWindowController()

    private let tabViewController = NSTabViewController()

    private init() {
        tabViewController.tabStyle = .toolbar

        tabViewController.addTabViewItem(Self.tab(title: "Downloads", symbol: "arrow.down.circle", view: DownloadsView()))
        tabViewController.addTabViewItem(Self.tab(title: "General", symbol: "gear", view: GeneralSettingsView()))
        if FeatureFlags.licensingEnabled {
            tabViewController.addTabViewItem(Self.tab(title: "License", symbol: "key", view: LicenseSettingsView()))
        }
        #if DEBUG
        if FeatureFlags.debugTabEnabled {
            tabViewController.addTabViewItem(Self.tab(title: "Debug", symbol: "ladybug", view: DebugSettingsView()))
        }
        #endif

        let window = NSWindow()
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = "Sidetrack"
        window.contentViewController = tabViewController
        window.isReleasedWhenClosed = false
        if !window.setFrameUsingName("MainWindow") {
            window.center()
        }
        window.setFrameAutosaveName("MainWindow")
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Brings the window to the front, activating the app. Safe to call whether
    /// the window is closed, hidden behind other apps, or already frontmost.
    func show() {
        tabViewController.selectedTabViewItemIndex = 0
        WindowPresenceCoordinator.shared.register(window!)
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
    }

    private static func tab<V: View>(title: String, symbol: String, view: V) -> NSTabViewItem {
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = .preferredContentSize
        let item = NSTabViewItem(viewController: hosting)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }
}
