# Phase 2: Licensing & In-App Telemetry

**Date:** 2026-05-15
**Status:** Approved

## Overview

Add a 5-download trial, Paddle license key activation, and TelemetryDeck in-app analytics to the Sidetrack macOS app. All licensing state is persisted in the Keychain. No backend is required beyond Paddle's existing API.

## Scope

- `LicenseManager` singleton: trial counter + license key, both in Keychain
- Gate in `DownloadManager.startDownload`
- `LicenseSheet` paywall UI (trial exhausted + license entry states)
- Settings section: license status, deactivate button
- TelemetryDeck SDK integration with a defined signal vocabulary

Out of scope: server-side license revocation, multi-seat license management, family/team licenses.

## LicenseManager

**File:** `Sidetrack/Managers/LicenseManager.swift`

A new `@Observable` singleton. Owns all license state. All reads/writes go through a private Keychain wrapper.

### Keychain entries

| Key | Type | Description |
|---|---|---|
| `sidetrack.trial.downloadsCompleted` | Int (4 bytes) | Number of completed downloads during trial |
| `sidetrack.license.key` | String (UTF-8) | Validated Paddle license key; absent if not licensed |

Both use `kSecClassGenericPassword` with `kSecAttrService = "com.yourapp.sidetrack"`.

### Public interface

```swift
var isLicensed: Bool         // license key present in Keychain
var trialRemaining: Int      // max(0, 5 - downloadsCompleted)
var canStartDownload: Bool   // isLicensed || trialRemaining > 0

func recordCompletedDownload()              // increments trial counter
func activate(key: String) async throws     // validates + stores key
func deactivate()                           // removes key from Keychain
```

### License validation

`activate(key:)` calls Paddle's license verification endpoint:

```
POST https://api.paddle.com/licenses/verify  (Paddle Classic)
```

or for Paddle Billing, verifies via the subscription/transaction lookup API. On HTTP 200 with a valid response body, the key is written to Keychain and `isLicensed` flips to `true`. On any failure (network error, invalid key, revoked), an error is thrown and nothing is written to Keychain.

If the network is unreachable during activation, throw a user-facing error: "Couldn't connect to Paddle. Check your internet connection and try again." Do not silently grant access.

## Gate Point

**File:** `Sidetrack/Managers/DownloadManager.swift`

`startDownload(url:suggestedFilename:)` checks `LicenseManager.shared.canStartDownload` before enqueuing. If false, it posts a `Notification` (e.g., `showPaywall`) on `NotificationCenter.default` instead of starting the download.

`completeItem(id:localURL:)` calls `LicenseManager.shared.recordCompletedDownload()` after marking the item done.

The gate is only in `DownloadManager` — `URLRouter` and other callers do not need to know about licensing.

## LicenseSheet UI

**File:** `Sidetrack/UI/LicenseSheet.swift`

A SwiftUI `View` presented as a `.sheet` from `PopoverView`. `PopoverView` observes `NotificationCenter` for `showPaywall` and sets a `@State var showingLicense = true` flag.

### State 1: Trial exhausted

```
[App icon]
You've used your 5 free downloads.

Sidetrack is $[price] — one-time purchase.

[Buy Now]          ← opens Paddle checkout URL in browser

Already purchased?  [Enter license key]  ← toggles to State 2
```

### State 2: License entry

```
License Key
[_________________________________]

[Activate]

Forgot your key?  [Recover license →]  ← opens /license-recovery on website

[← Back]
```

During activation, show a `ProgressView` inline. On success, dismiss the sheet and show a brief "Activated — thank you!" banner. On error, show the error message inline below the text field (not an alert).

## Settings Integration

**File:** `Sidetrack/UI/SettingsView.swift`

Add a "License" section below the existing settings:

- **Licensed:** Shows obfuscated key (first 4 + last 4 chars, rest as `•`) and a "Deactivate" button
- **Trial:** Shows "X downloads remaining" and a "Buy Now" link
- **Trial exhausted (unlicensed):** Shows "Trial complete" and a "Buy Now" + "Enter Key" button

Deactivate clears the Keychain entry and resets `isLicensed` to false. It does not reset the trial counter (deactivating to extend the trial is not a supported flow).

## TelemetryDeck Integration

**Package:** `https://github.com/TelemetryDeck/SwiftClient`

Initialize in `AppDelegate.applicationDidFinishLaunching`:

```swift
let config = TelemetryManagerConfiguration(appID: "[TelemetryDeck App ID]")
TelemetryManager.initialize(with: config)
```

The App ID is embedded in `Info.plist` as `TelemetryDeckAppID` (not a secret — TelemetryDeck identifiers are designed to be public).

### Signal vocabulary

| Signal | Where sent | Purpose |
|---|---|---|
| `app.launched` | `applicationDidFinishLaunching` | DAU / active user baseline |
| `download.started` | `DownloadManager.startDownload` | Usage volume |
| `download.completed` | `DownloadManager.completeItem` | Successful delivery rate |
| `download.failed` | `DownloadManager.failItem` | Error rate |
| `trial.gateHit` | `DownloadManager.startDownload` (when blocked) | Conversion funnel |
| `license.activated` | `LicenseManager.activate` (on success) | Conversion event |
| `license.deactivated` | `LicenseManager.deactivate` | Churn signal |
| `paywall.shown` | `LicenseSheet` on appear | Funnel step |
| `paywall.buyTapped` | "Buy Now" button | Funnel step |

No personally identifiable information is sent with any signal. No payload beyond the signal name is required for v1; additional metadata (e.g., OS version) is attached automatically by the TelemetryDeck SDK.

### User identifier

Generate a random UUID on first launch and store it in Keychain (`sidetrack.telemetry.userID`). Pass it as the `customerUserId` in each signal. This gives TelemetryDeck enough to count unique users per day while remaining privacy-preserving under their daily-rotating hash scheme.

## Testing

- Verify trial counter increments correctly and blocks at 6th download
- Verify Keychain entries survive app deletion and reinstall (trial counter persists)
- Verify `activate(key:)` correctly rejects an invalid key and does not write to Keychain
- Verify `deactivate()` clears the license but not the trial counter
- Verify TelemetryDeck signals appear in the dashboard within a few minutes of a test run
