# Sidetrack — Design Spec
**Date:** 2026-04-25
**Status:** Approved for implementation planning

---

## Overview

Sidetrack is a macOS menu bar app that silently intercepts URLs routed to it via OpenIn and either downloads the file to a local folder or opens the URL in a minimal built-in browser. It lives quietly in the menu bar and never opens a new tab in the user's primary browser.

**Platform:** macOS 14+ (Sonoma)
**Distribution:** Mac App Store, one-time purchase (~$5–$10)
**Language:** Swift, SwiftUI + AppKit hybrid

---

## App Identity

- **Name:** Sidetrack
- **Tagline:** URLs diverted, files delivered.
- **Icon:** Railroad track/switch symbol (reference: thenounproject.com/icon/rail-1095196/). License the icon or commission a custom version prior to App Store submission. Menu bar template image is a simplified version of the same symbol.

---

## URL Routing Logic

When macOS delivers a URL to Sidetrack (via `AppDelegate.application(_:open:)`), the router applies this decision tree:

1. **Extension check:** If the URL path has a file extension (e.g. `.jpg`, `.pdf`, `.zip`, `.mp4`), route to the Download Manager.
2. **HEAD request:** If no extension, perform a `URLSession` HEAD request and inspect the `Content-Type` response header.
   - File-like content types (`image/*`, `application/pdf`, `video/*`, `application/zip`, etc.) → Download Manager.
   - `text/html` or HEAD request failure → Browser Window.
3. The router never blocks the main thread; both paths are async.

---

## Architecture

### NSStatusItem + NSPopover (AppKit-anchored, SwiftUI views inside)

Four layers:

| Layer | Technology | Responsibility |
|---|---|---|
| URL Handler | `AppDelegate` | Receives URLs from macOS, feeds the router |
| URL Router | Swift async | Extension check → HEAD request → dispatch |
| Download Manager | `@Observable` class | Download queue, progress, history, file I/O |
| UI | AppKit + SwiftUI | Menu bar icon, popover, browser window, settings |

---

## Data Model

### DownloadItem

```swift
struct DownloadItem: Identifiable {
    let id: UUID
    let url: URL
    let filename: String
    var status: DownloadStatus   // queued | downloading | done | failed
    var progress: Double         // 0.0 – 1.0
    var bytesReceived: Int64
    var totalBytes: Int64?       // nil until server sends Content-Length
    let startedAt: Date
    var completedAt: Date?
    var localURL: URL?           // set on successful completion
    var errorMessage: String?
}
```

### DownloadManager

- Singleton `@Observable` class (main-thread safe for SwiftUI observation).
- Holds `var items: [DownloadItem]` — single source of truth for popover and icon badge.
- Uses `URLSession.downloadTask(with:)` with delegate callbacks for progress updates.
- On completion, moves the temp file to the configured destination using a security-scoped bookmark.
- Persists completed download history to `UserDefaults` (last 50 items, older entries pruned automatically).

### AppSettings

`@Observable` class backed by `UserDefaults`:

```swift
class AppSettings {
    var downloadFolder: URL      // default: ~/Downloads
    var startOnLogin: Bool       // default: false
    var downloadFolderBookmark: Data?  // security-scoped bookmark for sandbox
}
```

---

## UI

### Menu Bar Icon (`NSStatusItem`)

- Idle state: static railroad track symbol (custom template image, based on noun project reference icon).
- Active downloads: icon animates (pulsing or spinning indicator).
- Badge count: number of active downloads overlaid on icon.
- Clicking the icon toggles the popover.

### Popover (`NSPopover` hosting SwiftUI)

Option C layout — live progress + history:

- **Header:** App name + active download count badge.
- **Active downloads:** Each item shows filename, live progress bar, bytes/total, estimated time remaining.
- **Completed items:** Filename, file size, time ago, green checkmark. Clicking opens the file in Finder.
- **Failed items:** Filename, red indicator, short error message.
- **Footer:** "Open Downloads Folder" button + "Settings…" button.
- Items are sorted: active first, then completed/failed by recency.

### Browser Window (`NSWindow` + `WKWebView`)

Opens when the router determines a URL is a webpage:

- Default size: 1024 × 768, resizable.
- Toolbar: back button, forward button, stop/reload toggle button, URL display bar (read-only in v1).
- Multiple page URLs open separate independent windows.
- Closing a window has no effect on other windows or the menu bar app.

### Settings Window (`NSWindow` hosting SwiftUI)

- **Download Folder:** Path display + "Choose…" button (opens `NSOpenPanel`, saves security-scoped bookmark).
- **Start on Login:** Toggle, wired to `SMAppService.mainApp.register()` / `.unregister()`.

---

## Sandboxing & Entitlements (Mac App Store)

| Entitlement | Reason |
|---|---|
| `com.apple.security.app-sandbox` | Required for MAS |
| `com.apple.security.network.client` | URLSession downloads + WKWebView |
| `com.apple.security.files.downloads.read-write` | Default ~/Downloads destination |
| `com.apple.security.files.user-selected.read-write` | Custom folder via NSOpenPanel |

Custom download folder access uses security-scoped bookmarks: bookmark data stored in `UserDefaults`, resolved on each app launch.

---

## URL Registration

Registers as a handler for `http` and `https` URL schemes via `CFBundleURLTypes` in `Info.plist`. OpenIn is configured by the user to route specific URL patterns to Sidetrack. This does not affect system-default browser behavior.

---

## Error Handling & Notifications

### Notifications (`UNUserNotificationCenter`)

- Permission requested on first launch.
- **Success:** "filename downloaded" with "Open File" action button.
- **Failure:** "Download failed: filename" with error summary.

### Error States

- **Download failure:** Item marked failed in popover with error message. Menu bar icon briefly flashes red. No automatic retry in v1.
- **HEAD request failure:** Fall back to Browser Window rather than silently dropping the URL.
- **Disk space check:** Before moving completed temp file, verify available space. Fail with a clear error message if insufficient.
- **Custom folder unavailable:** Fall back to ~/Downloads and notify the user.

---

## Login Item

`SMAppService.mainApp.register()` / `.unregister()` on macOS 13+. No helper bundle required.

---

## Out of Scope (v1)

- Navigable URL bar in the browser window (read-only display only)
- Download retry
- Bandwidth throttling
- Browser history or bookmarks
- Multiple download folder destinations
- iOS / iPadOS version
