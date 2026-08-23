# Background Agent App Migration

**Date:** 2026-08-23
**Status:** Approved

## Overview

Convert Sidetrack from a menu bar app into a pure background ("agent") app. The app has no menu bar icon and no Dock icon while idle. Opening it from `/Applications`, Finder, or Alfred surfaces a single tabbed window; closing that window returns the app to invisibility while downloads and URL handling continue to work.

Licensing and the paywall are disabled in the same change: the code remains compiled and tested, but is unreachable and enforces nothing.

## Current state

- `LSUIElement` is already `YES` (`Sidetrack.xcodeproj/project.pbxproj:405`, `:455`) and `AppDelegate.applicationDidFinishLaunching` already calls `setActivationPolicy(.accessory)`. The Dock-icon half of the migration is done.
- The primary UI is an `NSPopover` anchored to an `NSStatusItem` (`UI/StatusBarController.swift`). Removing the status item removes the download list, the Settings entry point, the Quit button, and the active-download badge simultaneously. Those need new homes.
- Settings live in an AppKit `NSTabViewController` window built by `SettingsWindowController` (`AppDelegate.swift`), with SwiftUI tab content via `NSHostingController`.
- App target deployment target is macOS 14.6 (`project.pbxproj:411`), so SwiftUI's `defaultLaunchBehavior` (macOS 15.0) is unavailable.

## Scope

- Delete the status item and popover; move the download list into the tabbed window as its first tab
- Add an activation-policy coordinator driven by window visibility
- Handle reopen, cold launch, login launch, and URL launch distinctly
- Add an explicit Quit affordance
- Disable licensing and the paywall behind a feature flag

Out of scope: an `SMAppService.agent` + XPC split (unnecessary for a single process), any change to download mechanics, URL routing logic, Sparkle configuration, or the browser window's feature set.

## Architecture decision: who owns windows and the menu bar

**Chosen:** AppKit owns the windows; the SwiftUI `App` stays only to provide the default main menu.

`@main struct SidetrackApp` keeps its existing `Settings { EmptyView() }` scene — a SwiftUI `App` must declare at least one scene, and this one is never presented — and adds `.commands { CommandGroup(replacing: .appSettings) { } }` so the app menu's dead "Settings…" (⌘,) item, which would open that empty window, disappears. SwiftUI's default main menu supplies the Edit menu — the reason ⌘C/⌘V/⌘Z/⌘W work at all in an `.accessory` app once it flips to `.regular`, and required by the `WKWebView` browser windows. `AppDelegate` retains full control over window lifecycle and activation policy.

Rejected alternatives:

- **Pure AppKit entry point** (`main.swift` + hand-built `NSMenu`): ~50 lines re-implementing the menu SwiftUI provides free, with no offsetting benefit.
- **Full SwiftUI `Window` scene**: on macOS 14.6 there is no supported way to suppress a scene's window at launch, and reaching `openWindow` from `AppDelegate` requires a captured-action hack. `NSWindowDelegate` would still be needed for the policy flip.

## Lifecycle and activation policy

### The rule

The activation policy is `.regular` whenever any Sidetrack window is visible and `.accessory` when the last one closes. This covers both window types: the main window and every `BrowserWindowController` window. Browser windows need the menu bar as much as the main window does, because ⌘C, ⌘W, and ⌘L in a `WKWebView` are dispatched through the main menu.

### WindowPresenceCoordinator

**File:** `Sidetrack/UI/WindowPresenceCoordinator.swift`

A small class owned by `AppDelegate`, the single place the policy is changed.

```swift
final class WindowPresenceCoordinator: NSObject, NSWindowDelegate {
    func register(_ window: NSWindow)          // sets self as delegate, tracks the window
    func windowWillClose(_ notification: Notification)
    var visibleWindowCount: Int { get }
}
```

`register(_:)` is called by `MainWindowController` and `BrowserWindowController` as each window is created. `windowWillClose` removes the window from the tracked set and applies the policy. Because `windowWillClose` fires before the window is actually gone, the count is computed from the coordinator's own set, not from `NSApp.windows`.

The policy decision itself is a pure function, tested without AppKit:

```swift
enum ActivationPolicyRule {
    static func policy(forVisibleWindowCount count: Int) -> NSApplication.ActivationPolicy {
        count > 0 ? .regular : .accessory
    }
}
```

`BrowserWindowController.open(_:)` already calls `NSApp.activate(ignoringOtherApps:)`; it gains a `coordinator.register(window)` call and must set the policy to `.regular` *before* activating, otherwise the window appears without a menu bar.

Both window controllers set `window.isReleasedWhenClosed = false` so a closed window can be reopened, and `MainWindowController` remains a shared singleton while `BrowserWindowController` stays one-instance-per-URL as it is today.

### Launch paths

| Path | Behavior |
|---|---|
| Cold launch from /Applications, Finder, Alfred | Show main window on the Downloads tab |
| Reopen while running (`applicationShouldHandleReopen`) | Show main window, return `true` |
| Launched at login by `SMAppService.mainApp` | Stay invisible — no window |
| Launched to handle an http/https URL | No main window; route the URL as today |
| Last window closed | Keep running, return to `.accessory` |

`applicationShouldTerminateAfterLastWindowClosed` returns `false`, so closing the main window does not quit the app.

### LaunchContext

**File:** `Sidetrack/Routing/LaunchContext.swift`

Launch classification is extracted into a pure, testable function that takes the launch Apple event descriptor rather than reading global state:

```swift
enum LaunchContext {
    case normal   // user launched the app; show the window
    case login    // launched as a login item; stay invisible
    case url      // launched to open a URL/document; stay invisible

    static func classify(_ event: NSAppleEventDescriptor?) -> LaunchContext
}
```

Classification rules, in order:

1. `event?.eventID == kAEOpenApplication` and the `keyAEPropData` attribute descriptor's `enumCodeValue == keyAELaunchedAsLogInItem` → `.login`
2. `event?.eventID` is `kAEOpenDocuments` or `kAEGetURL` (or the event is absent while a URL argument is present) → `.url`
3. Otherwise → `.normal`

`applicationDidFinishLaunching` calls `LaunchContext.classify(NSAppleEventManager.shared().currentAppleEvent)` and shows the main window only for `.normal`.

Failure mode if classification is wrong: a login launch that misclassifies as `.normal` shows the window at login — visible, harmless, and correctable. The reverse (a user launch classified as `.login`) would leave the user with no UI, so `.normal` is the default for any unrecognized event.

The existing `CommandLine.arguments` development hook in `applicationDidFinishLaunching` — which routes a URL passed as a launch argument — is preserved, and its presence forces `.url`.

## UI restructuring

### Deleted

- `UI/StatusBarController.swift` in full: status item, popover, badge composition, global `NSEvent` monitor, and the 0.5s repeating animation timer.
- The `MenuBarIcon` image set from `Assets.xcassets` and the `statusBarController` property on `AppDelegate`.

### DownloadsView

`UI/PopoverView.swift` becomes `UI/DownloadsView.swift`. The list, sort order (active first, then finished by completion date), `DownloadRowView` usage, `Open Folder`, and `Clear` all carry over unchanged. Changes:

- The fixed `.frame(width: 300)` and `.frame(maxHeight: 320)` constraints are removed so the view fills a resizable window.
- The gear button is removed — General is now a sibling tab.
- The `.showPaywall` and `.quitApp` `NotificationCenter` listeners and the `LicenseSheet` presentation are removed (see Licensing below).
- An explicit **Quit** button remains in the footer. With no Dock icon and no status item, this is the only in-app way to quit; it calls `NSApp.terminate(nil)` immediately, matching today's popover behavior.

### MainWindowController

`SettingsWindowController` is renamed `MainWindowController` and moved out of `AppDelegate.swift` into `Sidetrack/UI/MainWindowController.swift`, since `AppDelegate.swift` now holds the launch and policy logic and should not also hold window construction.

Tabs, in order: **Downloads** (`arrow.down.circle`), **General** (`gear`), and **Debug** (`ladybug`) under `#if DEBUG`. The License tab is omitted while licensing is disabled.

The window gains `.miniaturizable` and `.resizable` in its style mask, `setFrameAutosaveName("MainWindow")` so size and position persist, and registration with `WindowPresenceCoordinator`. A `show()` method sets the policy to `.regular`, calls `NSApp.activate(ignoringOtherApps: true)`, selects the Downloads tab, and orders the window front — used by both the cold-launch and reopen paths.

## Disabling licensing and the paywall

Code stays compiled and tested; behavior is turned off at two points.

**File:** `Sidetrack/FeatureFlags.swift`

```swift
enum FeatureFlags {
    static let licensingEnabled = false
}
```

1. `LicenseManager.canStartDownload` returns `true` unconditionally when the flag is off. This is the single choke point: `DownloadManager.startDownload` (`Managers/DownloadManager.swift:38`) needs no change, and its paywall branch — the `trial.gateHit` telemetry signal, the `.showPaywall` post, and `NotificationManager.sendPaywallReached()` — simply never runs.
2. `MainWindowController` omits the License tab when the flag is off.

Everything else stays as-is and unreachable: `LicenseManager`, `UI/LicenseSheet.swift`, `UI/LicenseSettingsView.swift`, `Utilities/KeychainHelper.swift`, the `PAYWALL` notification category handling in `AppDelegate`, and the `.showPaywall` / `.quitApp` notification names. The Debug tab keeps its trial and license controls; they operate on `LicenseManager` directly and remain useful for verifying the code still works.

`LicenseManager.telemetryUserID` is licensing-independent and stays the `customUserID` for all TelemetryDeck signals — untouched.

Re-enabling later means flipping the flag and restoring the paywall's presentation path, which no longer exists in the popover. That path is a deliberate future task, not part of this change.

## Testing

Existing tests (`URLRouterTests`, `AppSettingsTests`, `DownloadManagerTests`, `LicenseManagerTests`) are pure-logic and must stay green.

New automated tests:

| Test | Assertion |
|---|---|
| `LaunchContextTests` | A login-item event classifies as `.login`; an open-documents/URL event as `.url`; a plain open-application event as `.normal`; a `nil` event as `.normal` |
| `ActivationPolicyRuleTests` | Count of 0 → `.accessory`; counts of 1 and 2 → `.regular` |
| `LicenseManagerTests` (added case) | With `licensingEnabled == false` and an exhausted trial, `canStartDownload` is `true` |

Window plumbing is verified manually, since it depends on LaunchServices and the window server:

1. Cold launch from `/Applications` shows the main window on the Downloads tab, with a Dock icon present.
2. Closing the window removes the Dock icon and the app keeps running (confirm in Activity Monitor).
3. `open -a Sidetrack` while running reopens the window.
4. ⌘C works in a browser window's selectable URL field, and ⌘W closes a browser window.
5. Enabling Start at Login, logging out, and logging back in leaves no window and no Dock icon.
6. Clicking a download link in the default browser downloads without surfacing the main window; the success notification still fires and its Open File action reveals the file.
7. A non-file link opens a browser window with a working menu bar; closing it returns the app to `.accessory`.
8. Quit from the Downloads tab terminates the app.

## Files changed

| File | Change |
|---|---|
| `Sidetrack/UI/StatusBarController.swift` | Deleted |
| `Sidetrack/UI/PopoverView.swift` | Renamed to `DownloadsView.swift`; reworked as above |
| `Sidetrack/UI/MainWindowController.swift` | New; replaces `SettingsWindowController` from `AppDelegate.swift` |
| `Sidetrack/UI/WindowPresenceCoordinator.swift` | New |
| `Sidetrack/Routing/LaunchContext.swift` | New |
| `Sidetrack/FeatureFlags.swift` | New |
| `Sidetrack/AppDelegate.swift` | Launch classification, reopen handling, terminate-after-last-window, coordinator ownership; window construction removed |
| `Sidetrack/SidetrackApp.swift` | `CommandGroup(replacing: .appSettings)` |
| `Sidetrack/UI/BrowserWindowController.swift` | Registers with the coordinator; sets `.regular` before activating |
| `Sidetrack/Managers/LicenseManager.swift` | `canStartDownload` respects the feature flag |
| `Sidetrack/Assets.xcassets/MenuBarIcon.imageset` | Deleted |
| `Sidetrack/SidetrackTests/` | `LaunchContextTests`, `ActivationPolicyRuleTests`, one added `LicenseManagerTests` case |
| `README.md` | Description updated: no longer "a menu bar app" |
