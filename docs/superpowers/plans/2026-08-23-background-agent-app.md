# Background Agent App Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn Sidetrack into a pure background app — no menu bar icon, no Dock icon while idle — that shows a single tabbed window when opened from /Applications, Finder, or Alfred, and disables licensing/paywall behavior without deleting the code.

**Architecture:** AppKit owns all windows and the app lifecycle; the SwiftUI `App` stays only to supply the default main menu (the Edit menu that makes ⌘C/⌘V/⌘W work once the app flips to `.regular`). A `WindowPresenceCoordinator` is the single place the activation policy changes: `.regular` while any window is open, `.accessory` when the last one closes. Launch intent (`normal` / `login` / `url`) is classified from the launch Apple event by a pure function so it can be tested without LaunchServices.

**Tech Stack:** Swift 5, SwiftUI + AppKit, XCTest, Xcode project with `PBXFileSystemSynchronizedRootGroup` (new files in `Sidetrack/` and `SidetrackTests/` are picked up automatically — **never hand-edit `project.pbxproj` to add a file**). Existing dependencies: Sparkle, TelemetryDeck. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-08-23-background-agent-app-design.md`

## Global Constraints

- Deployment target is **macOS 14.6** (`Sidetrack.xcodeproj/project.pbxproj:411`). `defaultLaunchBehavior`, `MenuBarExtra(isInserted:)`, and other macOS 15+ API are unavailable.
- `INFOPLIST_KEY_LSUIElement = YES` is already set (`project.pbxproj:405`, `:455`) and must stay. Never set `LSBackgroundOnly` — it prevents showing UI at all.
- Bundle identifier is `com.daedafusion.Sidetrack`. Keychain service string and notification names must not change.
- `FeatureFlags.licensingEnabled` ships as `false`. Licensing code stays compiled and tested; it is never deleted.
- All tests are XCTest. Run the full suite with:
  `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS'`
  Run one test class by appending `-only-testing:SidetrackTests/<ClassName>`.
- **Known-failing baseline:** on `main` (commit `56bf77f`), three `DownloadManagerTests` cases already fail with `Crash: Sidetrack ... libsystem_c.dylib: abort() called` — the set varies between runs among `test_historyPruning_capsAt50`, `test_startDownload_addsItemToList`, `test_startDownload_fallsBackToURLWhenNoSuggestion`, `test_startDownload_suggestedFilenameOverridesURL`. This is pre-existing and **out of scope**. Do not fix it here and do not treat it as a regression. Every step below that says "tests pass" means: your new tests pass, and no failure appears outside that known set.
- Commit after every task using Conventional Commits (`feat:`, `refactor:`, `test:`, `docs:`), matching the existing history.

---

### Task 1: Feature flag and licensing gate

**Files:**
- Create: `Sidetrack/Sidetrack/FeatureFlags.swift`
- Modify: `Sidetrack/Sidetrack/Managers/LicenseManager.swift:20-56`
- Test: `Sidetrack/SidetrackTests/LicenseManagerTests.swift`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `enum FeatureFlags { static let licensingEnabled: Bool }`
  - `LicenseManager.init(keychain: KeychainHelper = KeychainHelper(), licensingEnabled: Bool = FeatureFlags.licensingEnabled)`
  - `LicenseManager.canStartDownload: Bool` — now returns `true` unconditionally when licensing is disabled.

**Why the flag is injected:** a bare `static let` constant can only be tested in one state. Injecting it through `init` lets both branches be tested while production code still reads `FeatureFlags.licensingEnabled` by default. This is the spec's "single choke point" requirement, made testable.

- [ ] **Step 1: Write the failing tests**

Add to `Sidetrack/SidetrackTests/LicenseManagerTests.swift`, after `test_licensedManager_canAlwaysStartDownload()`:

```swift
    func test_licensingDisabled_allowsDownloadWithExhaustedTrial() {
        let disabled = LicenseManager(keychain: keychain, licensingEnabled: false)
        for _ in 0..<5 { disabled.recordCompletedDownload() }
        XCTAssertEqual(disabled.trialRemaining, 0)
        XCTAssertTrue(disabled.canStartDownload)
    }

    func test_licensingEnabled_blocksDownloadWithExhaustedTrial() {
        let enabled = LicenseManager(keychain: keychain, licensingEnabled: true)
        for _ in 0..<5 { enabled.recordCompletedDownload() }
        XCTAssertFalse(enabled.canStartDownload)
    }

    func test_defaultLicensingFlag_isDisabled() {
        XCTAssertFalse(FeatureFlags.licensingEnabled)
    }
```

Two existing tests assert trial-gate behavior through the default initializer and must now opt in to licensing explicitly. Change them:

```swift
    func test_canStartDownload_trueWhenTrialNotExhausted() {
        let gated = LicenseManager(keychain: keychain, licensingEnabled: true)
        XCTAssertTrue(gated.canStartDownload)
    }

    func test_canStartDownload_falseAfterFiveDownloads() {
        let gated = LicenseManager(keychain: keychain, licensingEnabled: true)
        for _ in 0..<5 { gated.recordCompletedDownload() }
        XCTAssertFalse(gated.canStartDownload)
    }
```

(Read the two existing bodies at `LicenseManagerTests.swift:49-61` before replacing them — they currently use the shared `manager` property built in `setUp`. Keep the same `keychain`, which `tearDown` already cleans up.)

- [ ] **Step 2: Run the tests to verify they fail**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS' -only-testing:SidetrackTests/LicenseManagerTests`
Expected: compile failure — `cannot find 'FeatureFlags' in scope` and `extra argument 'licensingEnabled' in call`.

- [ ] **Step 3: Create the feature flag**

Create `Sidetrack/Sidetrack/FeatureFlags.swift`:

```swift
import Foundation

/// Compile-time toggles for shipping behavior.
/// See docs/superpowers/specs/2026-08-23-background-agent-app-design.md
enum FeatureFlags {
    /// When false, the trial gate and paywall never fire and the License tab is hidden.
    /// The licensing code stays compiled and tested so it can be switched back on.
    static let licensingEnabled = false
}
```

- [ ] **Step 4: Gate `canStartDownload`**

In `Sidetrack/Sidetrack/Managers/LicenseManager.swift`, add the stored property next to the existing `private let keychain: KeychainHelper` (line 23):

```swift
    private let licensingEnabled: Bool
```

Replace `canStartDownload` (lines 42-44):

```swift
    var canStartDownload: Bool {
        guard licensingEnabled else { return true }
        return isLicensed || trialRemaining > 0
    }
```

Replace the initializer (lines 54-57):

```swift
    init(keychain: KeychainHelper = KeychainHelper(),
         licensingEnabled: Bool = FeatureFlags.licensingEnabled) {
        self.keychain = keychain
        self.licensingEnabled = licensingEnabled
        self.isLicensed = keychain.getString(key: licenseKeyName) != nil
    }
```

Leave `recordCompletedDownload`, `activate`, `deactivate`, `trialRemaining`, and the debug helpers untouched — the trial counter keeps ticking, it just gates nothing.

- [ ] **Step 5: Run the tests to verify they pass**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS' -only-testing:SidetrackTests/LicenseManagerTests`
Expected: PASS, all cases.

- [ ] **Step 6: Commit**

```bash
git add Sidetrack/Sidetrack/FeatureFlags.swift Sidetrack/Sidetrack/Managers/LicenseManager.swift Sidetrack/SidetrackTests/LicenseManagerTests.swift
git commit -m "feat: disable licensing behind FeatureFlags.licensingEnabled"
```

---

### Task 2: LaunchContext classification

**Files:**
- Create: `Sidetrack/Sidetrack/Routing/LaunchContext.swift`
- Test: `Sidetrack/SidetrackTests/LaunchContextTests.swift`

**Interfaces:**
- Consumes: nothing.
- Produces: `enum LaunchContext: Equatable { case normal, login, url }` with
  `static func classify(_ event: NSAppleEventDescriptor?, hasURLArgument: Bool = false) -> LaunchContext`

**Background:** when macOS launches an app it delivers an Apple event describing why. A plain user launch is `'oapp'` (open application). A login-item launch is also `'oapp'`, but carries a `'prdt'` (`keyAEPropData`) parameter whose enum code is `'lgin'` (`keyAELaunchedAsLogInItem`). Opening a document is `'odoc'`; opening a URL is `'GURL'`. The four-character codes are written as hex literals below because the Carbon constants bridge into Swift as `Int` and need noisy casts at every use site.

- [ ] **Step 1: Write the failing test**

Create `Sidetrack/SidetrackTests/LaunchContextTests.swift`:

```swift
import XCTest
@testable import Sidetrack

final class LaunchContextTests: XCTestCase {

    private func makeEvent(eventID: AEEventID, propData: OSType? = nil) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor.appleEvent(
            withEventClass: AEEventClass(0x61657674), // 'aevt' — kCoreEventClass
            eventID: eventID,
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        if let propData {
            event.setParam(NSAppleEventDescriptor(enumCode: propData),
                           forKeyword: AEKeyword(0x70726474)) // 'prdt' — keyAEPropData
        }
        return event
    }

    func test_plainOpenApplication_isNormal() {
        let event = makeEvent(eventID: AEEventID(0x6F617070)) // 'oapp'
        XCTAssertEqual(LaunchContext.classify(event), .normal)
    }

    func test_loginItemLaunch_isLogin() {
        let event = makeEvent(eventID: AEEventID(0x6F617070),  // 'oapp'
                              propData: OSType(0x6C67696E))    // 'lgin'
        XCTAssertEqual(LaunchContext.classify(event), .login)
    }

    func test_openDocuments_isURL() {
        let event = makeEvent(eventID: AEEventID(0x6F646F63)) // 'odoc'
        XCTAssertEqual(LaunchContext.classify(event), .url)
    }

    func test_getURL_isURL() {
        let event = makeEvent(eventID: AEEventID(0x4755524C)) // 'GURL'
        XCTAssertEqual(LaunchContext.classify(event), .url)
    }

    func test_missingEvent_isNormal() {
        XCTAssertEqual(LaunchContext.classify(nil), .normal)
    }

    func test_urlArgument_overridesEverything() {
        let event = makeEvent(eventID: AEEventID(0x6F617070)) // 'oapp'
        XCTAssertEqual(LaunchContext.classify(event, hasURLArgument: true), .url)
        XCTAssertEqual(LaunchContext.classify(nil, hasURLArgument: true), .url)
    }

    func test_unknownEvent_defaultsToNormal() {
        let event = makeEvent(eventID: AEEventID(0x7A7A7A7A)) // 'zzzz'
        XCTAssertEqual(LaunchContext.classify(event), .normal)
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS' -only-testing:SidetrackTests/LaunchContextTests`
Expected: compile failure — `cannot find 'LaunchContext' in scope`.

- [ ] **Step 3: Write the implementation**

Create `Sidetrack/Sidetrack/Routing/LaunchContext.swift`:

```swift
import AppKit

/// Why the app was launched. Only `.normal` shows the main window —
/// a login-item launch and a URL handoff both stay invisible.
enum LaunchContext: Equatable {
    case normal
    case login
    case url

    // Four-character codes as hex literals; the Carbon constants bridge in as Int.
    private static let openApplication = AEEventID(0x6F617070)    // 'oapp'
    private static let openDocuments = AEEventID(0x6F646F63)      // 'odoc'
    private static let getURL = AEEventID(0x4755524C)             // 'GURL'
    private static let propData = AEKeyword(0x70726474)           // 'prdt' keyAEPropData
    private static let launchedAsLogInItem = OSType(0x6C67696E)   // 'lgin'

    /// Anything unrecognized is `.normal`: showing a window the user did not ask for
    /// is recoverable, showing none when they double-clicked the app is not.
    static func classify(_ event: NSAppleEventDescriptor?,
                         hasURLArgument: Bool = false) -> LaunchContext {
        if hasURLArgument { return .url }
        guard let event else { return .normal }

        switch event.eventID {
        case openApplication:
            let isLogInItem = event.paramDescriptor(forKeyword: propData)?
                .enumCodeValue == launchedAsLogInItem
            return isLogInItem ? .login : .normal
        case openDocuments, getURL:
            return .url
        default:
            return .normal
        }
    }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS' -only-testing:SidetrackTests/LaunchContextTests`
Expected: PASS, 7 cases.

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/Routing/LaunchContext.swift Sidetrack/SidetrackTests/LaunchContextTests.swift
git commit -m "feat: classify launch intent from the launch Apple event"
```

---

### Task 3: Activation policy coordinator

**Files:**
- Create: `Sidetrack/Sidetrack/UI/WindowPresenceCoordinator.swift`
- Test: `Sidetrack/SidetrackTests/WindowPresenceCoordinatorTests.swift`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `enum ActivationPolicyRule { static func policy(forVisibleWindowCount: Int) -> NSApplication.ActivationPolicy }`
  - `@MainActor final class WindowPresenceCoordinator: NSObject, NSWindowDelegate` with
    `static let shared`, `init(applyPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = ...)`,
    `func register(_ window: NSWindow)`, `var visibleWindowCount: Int`

**Design notes:** the policy side effect is injected so tests never mutate the real `NSApp` policy (which would fight the test host). `register` deliberately does **not** touch `isReleasedWhenClosed` — `MainWindowController` sets that for itself in Task 4, and browser-window lifetime stays exactly as it is today.

- [ ] **Step 1: Write the failing test**

Create `Sidetrack/SidetrackTests/WindowPresenceCoordinatorTests.swift`:

```swift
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
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS' -only-testing:SidetrackTests/WindowPresenceCoordinatorTests -only-testing:SidetrackTests/ActivationPolicyRuleTests`
Expected: compile failure — `cannot find 'ActivationPolicyRule' in scope`.

- [ ] **Step 3: Write the implementation**

Create `Sidetrack/Sidetrack/UI/WindowPresenceCoordinator.swift`:

```swift
import AppKit

/// The one rule: visible windows mean a Dock icon and a menu bar, none means invisible.
enum ActivationPolicyRule {
    static func policy(forVisibleWindowCount count: Int) -> NSApplication.ActivationPolicy {
        count > 0 ? .regular : .accessory
    }
}

/// Tracks every window the app opens and owns the activation policy.
/// This is the only place `setActivationPolicy` is called.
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
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS' -only-testing:SidetrackTests/WindowPresenceCoordinatorTests -only-testing:SidetrackTests/ActivationPolicyRuleTests`
Expected: PASS, 8 cases.

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/UI/WindowPresenceCoordinator.swift Sidetrack/SidetrackTests/WindowPresenceCoordinatorTests.swift
git commit -m "feat: add window presence coordinator owning activation policy"
```

---

### Task 4: Extract MainWindowController

**Files:**
- Create: `Sidetrack/Sidetrack/UI/MainWindowController.swift`
- Modify: `Sidetrack/Sidetrack/AppDelegate.swift:82-125` (delete the `SettingsWindowController` class)
- Modify: `Sidetrack/Sidetrack/UI/PopoverView.swift:93-96` (gear button target)

**Interfaces:**
- Consumes: `WindowPresenceCoordinator.shared` (Task 3), `FeatureFlags.licensingEnabled` (Task 1).
- Produces: `@MainActor final class MainWindowController: NSWindowController` with `static let shared` and `func show()`.

The app still has its status item and popover after this task; only the settings window moves house and gains a `show()` entry point. Downloads becomes a tab in Task 5.

- [ ] **Step 1: Create the window controller**

Create `Sidetrack/Sidetrack/UI/MainWindowController.swift`. This is the existing `SettingsWindowController` (currently at the bottom of `AppDelegate.swift`) renamed, with four changes: resizable/miniaturizable style mask, frame autosave, coordinator registration, and a `show()` method.

```swift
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

        let window = NSWindow()
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = "Sidetrack"
        window.contentViewController = tabViewController
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MainWindow")
        window.center()
        super.init(window: window)

        tabViewController.addTabViewItem(Self.tab(title: "General", symbol: "gear", view: GeneralSettingsView()))
        if FeatureFlags.licensingEnabled {
            tabViewController.addTabViewItem(Self.tab(title: "License", symbol: "key", view: LicenseSettingsView()))
        }
        #if DEBUG
        tabViewController.addTabViewItem(Self.tab(title: "Debug", symbol: "ladybug", view: DebugSettingsView()))
        #endif

        WindowPresenceCoordinator.shared.register(window)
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
```

Note `show()` re-registers the window: after a close, the coordinator has dropped it, so re-registering is what flips the policy back to `.regular`. `register` is idempotent (Task 3 test `test_registeringSameWindowTwice_countsOnce`).

- [ ] **Step 2: Delete the old class from AppDelegate**

In `Sidetrack/Sidetrack/AppDelegate.swift`, delete the entire `// MARK: - Settings Window` section — the `SettingsWindowController` class and its MARK comment (lines 82 through the end of the file). Leave the `UNUserNotificationCenterDelegate` extension in place.

- [ ] **Step 3: Point the popover's gear button at the new controller**

In `Sidetrack/Sidetrack/UI/PopoverView.swift`, replace the gear button action:

```swift
            Button {
                MainWindowController.shared.show()
            } label: {
                Image(systemName: "gear")
            }
```

- [ ] **Step 4: Build and run the full suite**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS'`
Expected: builds clean; no failures outside the known-failing `DownloadManagerTests` baseline.

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/UI/MainWindowController.swift Sidetrack/Sidetrack/AppDelegate.swift Sidetrack/Sidetrack/UI/PopoverView.swift
git commit -m "refactor: extract MainWindowController from AppDelegate"
```

---

### Task 5: DownloadsView and the Downloads tab

**Files:**
- Rename: `Sidetrack/Sidetrack/UI/PopoverView.swift` → `Sidetrack/Sidetrack/UI/DownloadsView.swift`
- Modify: `Sidetrack/Sidetrack/UI/MainWindowController.swift` (add Downloads as the first tab)
- Modify: `Sidetrack/Sidetrack/UI/StatusBarController.swift:19` (host the renamed view)

**Interfaces:**
- Consumes: `MainWindowController` (Task 4).
- Produces: `struct DownloadsView: View` — the download list with Open Folder, Clear, and Quit.

- [ ] **Step 1: Rename the file with git**

```bash
git mv Sidetrack/Sidetrack/UI/PopoverView.swift Sidetrack/Sidetrack/UI/DownloadsView.swift
```

- [ ] **Step 2: Rewrite the view**

Replace the contents of `Sidetrack/Sidetrack/UI/DownloadsView.swift` with the version below. Compared to `PopoverView` it: renames the struct, drops the fixed `width: 300` and `maxHeight: 320` frames so it fills a resizable window, drops the paywall sheet and both `NotificationCenter` listeners, drops the gear button (General is a sibling tab now), and keeps an explicit Quit button — with no Dock icon and no status item, it is the only in-app way to quit.

```swift
import SwiftUI

struct DownloadsView: View {
    @State private var manager = DownloadManager.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            itemList
            Divider()
            footer
        }
        .frame(minWidth: 380, minHeight: 300)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("Downloads")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            if manager.activeCount > 0 {
                Text("\(manager.activeCount)")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Item List

    private var itemList: some View {
        Group {
            if manager.items.isEmpty {
                Text("No downloads yet")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(sortedItems) { item in
                            DownloadRowView(item: item)
                                .padding(.horizontal, 12)
                            if item.id != sortedItems.last?.id {
                                Divider().padding(.leading, 12)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private var sortedItems: [DownloadItem] {
        let active = manager.items.filter { $0.status == .queued || $0.status == .downloading }
        let finished = manager.items.filter { $0.status == .done || $0.status == .failed }
            .sorted { ($0.completedAt ?? $0.startedAt) > ($1.completedAt ?? $1.startedAt) }
        return active + finished
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Open Folder") {
                NSWorkspace.shared.open(AppSettings.shared.resolvedDownloadFolder())
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))

            Spacer()

            Button("Clear") {
                manager.clearHistory()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .disabled(manager.items.filter { $0.status == .done || $0.status == .failed }.isEmpty)

            // Sidetrack has no Dock icon and no menu bar item — this is the only way out.
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
                    .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
```

- [ ] **Step 3: Update the popover's hosted view**

In `Sidetrack/Sidetrack/UI/StatusBarController.swift:19`, change:

```swift
        popover.contentViewController = NSHostingController(rootView: DownloadsView())
```

(The status item is deleted in Task 6; this keeps the build green in the meantime.)

- [ ] **Step 4: Add Downloads as the first tab**

In `Sidetrack/Sidetrack/UI/MainWindowController.swift`, add this line immediately **before** the existing General tab line:

```swift
        tabViewController.addTabViewItem(Self.tab(title: "Downloads", symbol: "arrow.down.circle", view: DownloadsView()))
```

- [ ] **Step 5: Build and run the full suite**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS'`
Expected: builds clean; no failures outside the known baseline.

- [ ] **Step 6: Commit**

```bash
git add Sidetrack/Sidetrack/UI/DownloadsView.swift Sidetrack/Sidetrack/UI/MainWindowController.swift Sidetrack/Sidetrack/UI/StatusBarController.swift
git commit -m "feat: move the download list into a Downloads tab"
```

---

### Task 6: Remove the status item and rewire the lifecycle

**Files:**
- Delete: `Sidetrack/Sidetrack/UI/StatusBarController.swift`
- Delete: `Sidetrack/Sidetrack/Assets.xcassets/MenuBarIcon.imageset/`
- Modify: `Sidetrack/Sidetrack/AppDelegate.swift`
- Modify: `Sidetrack/Sidetrack/SidetrackApp.swift`

**Interfaces:**
- Consumes: `LaunchContext.classify` (Task 2), `WindowPresenceCoordinator.shared` (Task 3), `MainWindowController.shared.show()` (Task 4).
- Produces: the finished background-app behavior. Nothing later depends on it.

**On the URL-launch race:** `application(_:open:)` can arrive either just before or just after `applicationDidFinishLaunching`. Classification alone can therefore miss a URL launch. The fix is a `handledURLDuringLaunch` flag plus one main-queue hop before showing the window, so both orderings are covered.

- [ ] **Step 1: Delete the status bar controller and its icon**

```bash
git rm Sidetrack/Sidetrack/UI/StatusBarController.swift
git rm -r Sidetrack/Sidetrack/Assets.xcassets/MenuBarIcon.imageset
```

- [ ] **Step 2: Rewrite AppDelegate's launch handling**

In `Sidetrack/Sidetrack/AppDelegate.swift`, replace everything from the `var statusBarController` property through the end of `applicationWillTerminate` with:

```swift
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
```

Keep the existing imports and the `UNUserNotificationCenterDelegate` extension unchanged — including the `PAYWALL` case, which is now unreachable but stays compiled per the spec.

- [ ] **Step 3: Remove the dead Settings menu item**

Replace `Sidetrack/Sidetrack/SidetrackApp.swift` with:

```swift
//
//  SidetrackApp.swift
//  Sidetrack
//
//  Created by Mark Philpot on 4/25/26.
//

import SwiftUI

@main
struct SidetrackApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    // A SwiftUI App must declare a scene. This one is never presented — windows are
    // owned by MainWindowController — but the App gives us the default main menu,
    // which is what makes ⌘C/⌘V/⌘W work once the app flips to .regular.
    var body: some Scene {
        Settings { EmptyView() }
            .commands {
                // Nothing opens the Settings scene, so hide its ⌘, menu item.
                CommandGroup(replacing: .appSettings) { }
            }
    }
}
```

- [ ] **Step 4: Build and run the full suite**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS'`
Expected: builds clean with no reference to `StatusBarController` or `MenuBarIcon` remaining; no failures outside the known baseline.

Then confirm nothing still references the deleted pieces:

```bash
grep -rn "StatusBarController\|MenuBarIcon\|PopoverView" Sidetrack/Sidetrack Sidetrack/SidetrackTests
```
Expected: no output.

- [ ] **Step 5: Commit**

```bash
git add -A Sidetrack/Sidetrack
git commit -m "feat: make Sidetrack a pure background agent app"
```

---

### Task 7: Register browser windows with the coordinator

**Files:**
- Modify: `Sidetrack/Sidetrack/UI/BrowserWindowController.swift:14-19`

**Interfaces:**
- Consumes: `WindowPresenceCoordinator.shared` (Task 3).
- Produces: nothing new.

Browser windows need the menu bar as much as the main window does — ⌘C, ⌘W, and ⌘L inside a `WKWebView` are all dispatched through it. Registering before `showWindow` means the policy is `.regular` by the time the window appears; without that ordering the window shows up with no menu bar.

- [ ] **Step 1: Register on open**

In `Sidetrack/Sidetrack/UI/BrowserWindowController.swift`, replace the `open` method:

```swift
    // Opens a URL in a new browser window. Each call creates a new independent window.
    static func open(_ url: URL) {
        let controller = BrowserWindowController(url: url)
        if let window = controller.window {
            // Register before showing: the window must appear with a menu bar already up.
            WindowPresenceCoordinator.shared.register(window)
        }
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
```

Do not change `isReleasedWhenClosed` or add controller retention here — browser window lifetime stays exactly as it is today; changing it is out of scope for this migration.

- [ ] **Step 2: Build and run the full suite**

Run: `xcodebuild test -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -destination 'platform=macOS'`
Expected: builds clean; no failures outside the known baseline.

- [ ] **Step 3: Commit**

```bash
git add Sidetrack/Sidetrack/UI/BrowserWindowController.swift
git commit -m "feat: give browser windows a menu bar via the presence coordinator"
```

---

### Task 8: Manual verification and docs

**Files:**
- Modify: `README.md:3`

**Interfaces:**
- Consumes: everything above.
- Produces: a verified build.

The window behavior below depends on LaunchServices and the window server, which unit tests cannot exercise. Run every step and record the result.

- [ ] **Step 1: Build a Release app to test against**

Build Debug, not Release: the Release configuration signs with a Developer ID certificate that only CI has imported.

```bash
xcodebuild build -project Sidetrack/Sidetrack.xcodeproj -scheme Sidetrack -configuration Debug -derivedDataPath /tmp/sidetrack-build
open /tmp/sidetrack-build/Build/Products/Debug/Sidetrack.app
```

The Debug build shows an extra Debug tab (`#if DEBUG`); that is expected and useful here.

- [ ] **Step 2: Walk the checklist**

1. **Cold launch** — the app opens showing the window on the Downloads tab, with a Dock icon present.
2. **Close the window** — the Dock icon disappears; `pgrep -x Sidetrack` still prints a PID.
3. **Reopen** — `open /tmp/sidetrack-build/Build/Products/Debug/Sidetrack.app` brings the window back with the Dock icon.
4. **Editing shortcuts** — with the window open, ⌘C copies from a text field in General; ⌘W closes the window.
5. **Download routing, app already running** — with the window closed, click a direct file link (for example a `.zip` or `.torrent`) from a browser configured to hand off to Sidetrack. The file downloads, the success notification fires, and **the main window does not appear**.
6. **Browser routing** — hand off a non-file URL. A browser window opens with a working menu bar; ⌘C works in it; closing it removes the Dock icon.
7. **Login launch** — enable Start at Login in General, log out and back in. Sidetrack is running (`pgrep -x Sidetrack`) with no window and no Dock icon.
8. **Quit** — the Quit button in the Downloads tab terminates the app; `pgrep -x Sidetrack` prints nothing.

9. **URL launch from cold start** — quit Sidetrack, then run `open -a /tmp/sidetrack-build/Build/Products/Debug/Sidetrack.app --args https://example.com/file.zip`. This exercises the `.url` launch path: the download starts and no main window appears.

- [ ] **Step 3: Update the README**

In `README.md`, replace line 3:

```markdown
A macOS background app for sideloading video content. It runs invisibly — no Dock icon, no menu bar item — and shows its window when you open it from /Applications, Finder, or a launcher.
```

- [ ] **Step 4: Commit**

```bash
git add README.md
git commit -m "docs: describe Sidetrack as a background app"
```

---

## Notes for the reviewer

- **Licensing is inert, not gone.** `LicenseManager`, `LicenseSheet`, `LicenseSettingsView`, `KeychainHelper`, and the `PAYWALL` notification category all still compile and are still tested. Turning licensing back on later needs one more piece of work the spec calls out explicitly: the paywall's only presentation path was the popover, so it needs a new home before `FeatureFlags.licensingEnabled` can flip to `true`.
- **The pre-existing `DownloadManagerTests` crashes are untouched by this work.** They reproduce on `main` at commit `56bf77f` with `-only-testing:SidetrackTests/DownloadManagerTests`. Worth its own debugging session.
