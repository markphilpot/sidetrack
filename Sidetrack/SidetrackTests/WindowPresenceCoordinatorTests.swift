import XCTest
import AppKit
@testable import Sidetrack

final class ActivationPolicyRuleTests: XCTestCase {
    func test_noWindows_isAccessory() {
        XCTAssertEqual(ActivationPolicyRule.policy(forVisibleWindowCount: 0), .accessory)
    }

    func test_oneWindow_isRegular() {
        XCTAssertEqual(ActivationPolicyRule.policy(forVisibleWindowCount: 1), .regular)
    }

    func test_manyWindows_isRegular() {
        XCTAssertEqual(ActivationPolicyRule.policy(forVisibleWindowCount: 5), .regular)
    }
}

@MainActor
final class WindowPresenceCoordinatorTests: XCTestCase {

    private func makeWindow() -> NSWindow {
        NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                 styleMask: [.titled, .closable],
                 backing: .buffered,
                 defer: true)
    }

    func test_registeringWindow_countsItAndGoesRegular() {
        var applied: [NSApplication.ActivationPolicy] = []
        let coordinator = WindowPresenceCoordinator { applied.append($0) }

        coordinator.register(makeWindow())

        XCTAssertEqual(coordinator.visibleWindowCount, 1)
        XCTAssertEqual(applied.last, .regular)
    }

    func test_closingLastWindow_goesAccessory() {
        var applied: [NSApplication.ActivationPolicy] = []
        let coordinator = WindowPresenceCoordinator { applied.append($0) }
        let window = makeWindow()
        coordinator.register(window)

        coordinator.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: window))

        XCTAssertEqual(coordinator.visibleWindowCount, 0)
        XCTAssertEqual(applied.last, .accessory)
    }

    func test_closingOneOfTwoWindows_staysRegular() {
        var applied: [NSApplication.ActivationPolicy] = []
        let coordinator = WindowPresenceCoordinator { applied.append($0) }
        let first = makeWindow()
        coordinator.register(first)
        coordinator.register(makeWindow())

        coordinator.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: first))

        XCTAssertEqual(coordinator.visibleWindowCount, 1)
        XCTAssertEqual(applied.last, .regular)
    }

    func test_registeringSameWindowTwice_countsOnce() {
        let coordinator = WindowPresenceCoordinator { _ in }
        let window = makeWindow()

        coordinator.register(window)
        coordinator.register(window)

        XCTAssertEqual(coordinator.visibleWindowCount, 1)
    }

    func test_becomesWindowDelegate() {
        let coordinator = WindowPresenceCoordinator { _ in }
        let window = makeWindow()

        coordinator.register(window)

        XCTAssertTrue(window.delegate === coordinator)
    }
}
