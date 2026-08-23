import AppKit

/// The one rule: visible windows mean a Dock icon and a menu bar, none means invisible.
enum ActivationPolicyRule {
    static func policy(forVisibleWindowCount count: Int) -> NSApplication.ActivationPolicy {
        count > 0 ? .regular : .accessory
    }
}

/// Tracks every window the app opens and owns the activation policy.
/// This is the only place `setActivationPolicy` is called in response to window presence.
@MainActor
final class WindowPresenceCoordinator: NSObject, NSWindowDelegate {
    static let shared = WindowPresenceCoordinator()

    private let applyPolicy: (NSApplication.ActivationPolicy) -> Void
    private var trackedWindows: [ObjectIdentifier: NSWindow] = [:]

    init(applyPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = { NSApp.setActivationPolicy($0) }) {
        self.applyPolicy = applyPolicy
        super.init()
    }

    var visibleWindowCount: Int { trackedWindows.count }

    /// Call as each window is created, before it is ordered front, so the
    /// menu bar exists by the time the window appears.
    func register(_ window: NSWindow) {
        window.delegate = self
        trackedWindows[ObjectIdentifier(window)] = window
        updatePolicy()
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        trackedWindows.removeValue(forKey: ObjectIdentifier(window))
        updatePolicy()
    }

    // MARK: - Private

    private func updatePolicy() {
        applyPolicy(ActivationPolicyRule.policy(forVisibleWindowCount: visibleWindowCount))
    }
}
