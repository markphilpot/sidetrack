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

        // The window owns its size; tabs never drive it (see `tab(title:symbol:view:)`),
        // so switching tabs cannot resize the window. Downloads is the tab we size from.
        // The minimum width is Downloads' minimum widened to fit GeneralSettingsView,
        // whose 380pt form plus padding needs a little more room than Downloads does.
        window.contentMinSize = NSSize(width: Self.minContentWidth,
                                       height: DownloadsView.minSize.height)
        window.setContentSize(NSSize(width: DownloadsView.idealSize.width,
                                     height: DownloadsView.idealSize.height))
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

    /// GeneralSettingsView is a 380pt-wide form plus default padding, so it needs
    /// slightly more width than Downloads' own 380pt minimum. Taking the larger of
    /// the two keeps either tab from clipping at the smallest allowed window size.
    private static let minContentWidth: CGFloat = 420

    private static func tab<V: View>(title: String, symbol: String, view: V) -> NSTabViewItem {
        // Deliberately NOT `.preferredContentSize`: that makes each tab report its own
        // ideal size, and NSTabViewController then resizes the window on every tab
        // switch. The window sets its size once instead, in init.
        let hosting = NSHostingController(rootView: view)
        let item = NSTabViewItem(viewController: hosting)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }
}
