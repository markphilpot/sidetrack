# Phase 2: Licensing & In-App Telemetry Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a 5-download Keychain-backed trial, Paddle license key activation, a paywall sheet UI, a license section in Settings, and TelemetryDeck in-app analytics.

**Architecture:** A new `LicenseManager` singleton owns all licensing state via a thin `KeychainHelper`. `DownloadManager.startDownload` checks `LicenseManager.canStartDownload` before enqueuing; on refusal it posts a notification that `PopoverView` observes to present `LicenseSheet`. TelemetryDeck is initialized in `AppDelegate` and called at key events throughout.

**Tech Stack:** Swift, SwiftUI, Security framework (Keychain), Paddle Billing API, TelemetryDeck Swift SDK (SPM).

---

## File Map

| File | Action |
|---|---|
| `Sidetrack/Sidetrack/Utilities/KeychainHelper.swift` | Create — thin SecItem wrapper |
| `Sidetrack/Sidetrack/Managers/LicenseManager.swift` | Create — trial counter + license activation |
| `Sidetrack/Sidetrack/UI/LicenseSheet.swift` | Create — paywall + license entry UI |
| `Sidetrack/Sidetrack/Managers/DownloadManager.swift` | Modify — gate in startDownload, record in completeItem |
| `Sidetrack/Sidetrack/UI/PopoverView.swift` | Modify — observe paywall notification, present LicenseSheet |
| `Sidetrack/Sidetrack/UI/SettingsView.swift` | Modify — add License section |
| `Sidetrack/Sidetrack/AppDelegate.swift` | Modify — initialize TelemetryDeck |
| `Sidetrack/SidetrackTests/LicenseManagerTests.swift` | Create — unit tests |

---

### Task 1: Create KeychainHelper

A thin wrapper around `SecItemAdd`, `SecItemCopyMatching`, `SecItemUpdate`, and `SecItemDelete`. Accepts a `service` parameter at init so tests can use an isolated service identifier.

**Files:**
- Create: `Sidetrack/Sidetrack/Utilities/KeychainHelper.swift`
- Create: `Sidetrack/SidetrackTests/LicenseManagerTests.swift` (test file, used in Tasks 1–3)

- [ ] **Step 1: Write the failing test for KeychainHelper read/write**

`Sidetrack/SidetrackTests/LicenseManagerTests.swift`:
```swift
import XCTest
@testable import Sidetrack

final class LicenseManagerTests: XCTestCase {
    var keychain: KeychainHelper!
    let testService = "com.daedafusion.Sidetrack.tests.\(UUID().uuidString)"

    override func setUp() {
        super.setUp()
        keychain = KeychainHelper(service: testService)
    }

    override func tearDown() {
        keychain.deleteString(key: "test.string")
        keychain.deleteInt(key: "test.int")
        super.tearDown()
    }

    func test_keystoreString_roundtrips() {
        keychain.setString("hello", key: "test.string")
        XCTAssertEqual(keychain.getString(key: "test.string"), "hello")
    }

    func test_keystoreInt_roundtrips() {
        keychain.setInt(42, key: "test.int")
        XCTAssertEqual(keychain.getInt(key: "test.int"), 42)
    }

    func test_deleteString_removesValue() {
        keychain.setString("bye", key: "test.string")
        keychain.deleteString(key: "test.string")
        XCTAssertNil(keychain.getString(key: "test.string"))
    }
}
```

- [ ] **Step 2: Run the test to confirm it fails**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -testPlan SidetrackTests \
  -only-testing:SidetrackTests/LicenseManagerTests/test_keystoreString_roundtrips \
  2>&1 | grep -E "FAILED|error:|KeychainHelper"
```
Expected: compile error — `KeychainHelper` not defined.

- [ ] **Step 3: Implement KeychainHelper**

`Sidetrack/Sidetrack/Utilities/KeychainHelper.swift`:
```swift
import Foundation
import Security

struct KeychainHelper {
    let service: String

    init(service: String = "com.daedafusion.Sidetrack") {
        self.service = service
    }

    func setString(_ value: String, key: String) {
        guard let data = value.data(using: .utf8) else { return }
        var query = baseQuery(key: key)
        if SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess {
            SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        } else {
            query[kSecValueData as String] = data
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    func getString(key: String) -> String? {
        var query = baseQuery(key: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func deleteString(key: String) {
        SecItemDelete(baseQuery(key: key) as CFDictionary)
    }

    func setInt(_ value: Int, key: String) {
        var int = value
        let data = Data(bytes: &int, count: MemoryLayout<Int>.size)
        var query = baseQuery(key: key)
        if SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess {
            SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        } else {
            query[kSecValueData as String] = data
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    func getInt(key: String) -> Int? {
        var query = baseQuery(key: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              data.count == MemoryLayout<Int>.size else { return nil }
        return data.withUnsafeBytes { $0.load(as: Int.self) }
    }

    func deleteInt(key: String) {
        SecItemDelete(baseQuery(key: key) as CFDictionary)
    }

    private func baseQuery(key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }
}
```

- [ ] **Step 4: Run the tests to confirm they pass**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -only-testing:SidetrackTests/LicenseManagerTests \
  2>&1 | grep -E "passed|failed|error:"
```
Expected: all 3 Keychain tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/Utilities/KeychainHelper.swift \
        Sidetrack/SidetrackTests/LicenseManagerTests.swift
git commit -m "feat: add KeychainHelper for secure key/value storage"
```

---

### Task 2: Create LicenseManager — trial counter

**Files:**
- Create: `Sidetrack/Sidetrack/Managers/LicenseManager.swift`
- Modify: `Sidetrack/SidetrackTests/LicenseManagerTests.swift`

- [ ] **Step 1: Write failing tests for trial counter**

Append to `LicenseManagerTests.swift` (inside the class, after the existing tests):
```swift
    // MARK: - Trial counter

    var manager: LicenseManager!

    override func setUp() {
        super.setUp()
        keychain = KeychainHelper(service: testService)
        manager = LicenseManager(keychain: KeychainHelper(service: testService))
    }

    func test_initialTrialRemaining_isFive() {
        XCTAssertEqual(manager.trialRemaining, 5)
    }

    func test_canStartDownload_trueWhenTrialNotExhausted() {
        XCTAssertTrue(manager.canStartDownload)
    }

    func test_recordCompletedDownload_decrementsRemaining() {
        manager.recordCompletedDownload()
        XCTAssertEqual(manager.trialRemaining, 4)
    }

    func test_canStartDownload_falseAfterFiveDownloads() {
        for _ in 0..<5 { manager.recordCompletedDownload() }
        XCTAssertFalse(manager.canStartDownload)
    }

    func test_trialCounter_persistsAcrossManagerInstances() {
        manager.recordCompletedDownload()
        manager.recordCompletedDownload()
        let manager2 = LicenseManager(keychain: KeychainHelper(service: testService))
        XCTAssertEqual(manager2.trialRemaining, 3)
    }
```

- [ ] **Step 2: Run tests to confirm they fail**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -only-testing:SidetrackTests/LicenseManagerTests \
  2>&1 | grep -E "passed|failed|error:"
```
Expected: compile error — `LicenseManager` not defined.

- [ ] **Step 3: Implement LicenseManager (trial counter only)**

`Sidetrack/Sidetrack/Managers/LicenseManager.swift`:
```swift
import Foundation
import Observation

@Observable
final class LicenseManager {
    static let shared = LicenseManager()

    private let keychain: KeychainHelper
    private let trialLimit = 5
    private let trialKey = "sidetrack.trial.downloadsCompleted"
    private let licenseKey = "sidetrack.license.key"

    private(set) var isLicensed: Bool = false

    var trialRemaining: Int {
        max(0, trialLimit - (keychain.getInt(key: trialKey) ?? 0))
    }

    var canStartDownload: Bool {
        isLicensed || trialRemaining > 0
    }

    init(keychain: KeychainHelper = KeychainHelper()) {
        self.keychain = keychain
        self.isLicensed = keychain.getString(key: licenseKey) != nil
    }

    func recordCompletedDownload() {
        guard !isLicensed else { return }
        let current = keychain.getInt(key: trialKey) ?? 0
        keychain.setInt(current + 1, key: trialKey)
    }
}
```

- [ ] **Step 4: Run tests to confirm they pass**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -only-testing:SidetrackTests/LicenseManagerTests \
  2>&1 | grep -E "passed|failed|error:"
```
Expected: all 8 tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/Managers/LicenseManager.swift \
        Sidetrack/SidetrackTests/LicenseManagerTests.swift
git commit -m "feat: add LicenseManager with Keychain-backed trial counter"
```

---

### Task 3: Add license activation to LicenseManager

**Files:**
- Modify: `Sidetrack/Sidetrack/Managers/LicenseManager.swift`
- Modify: `Sidetrack/SidetrackTests/LicenseManagerTests.swift`

- [ ] **Step 1: Write failing tests for activation**

Append to `LicenseManagerTests.swift`:
```swift
    // MARK: - License activation

    func test_activate_withValidKey_setsIsLicensed() async throws {
        // This test requires network or a mock. For unit testing, we test
        // that a pre-seeded key in Keychain sets isLicensed on init.
        let keychain2 = KeychainHelper(service: testService)
        keychain2.setString("TEST-VALID-KEY", key: "sidetrack.license.key")
        let manager2 = LicenseManager(keychain: keychain2)
        XCTAssertTrue(manager2.isLicensed)
        keychain2.deleteString(key: "sidetrack.license.key")
    }

    func test_deactivate_clearsLicense() {
        let keychain2 = KeychainHelper(service: testService)
        keychain2.setString("TEST-KEY", key: "sidetrack.license.key")
        let manager2 = LicenseManager(keychain: keychain2)
        manager2.deactivate()
        XCTAssertFalse(manager2.isLicensed)
        XCTAssertNil(keychain2.getString(key: "sidetrack.license.key"))
    }

    func test_deactivate_doesNotResetTrialCounter() {
        let keychain2 = KeychainHelper(service: testService)
        keychain2.setString("TEST-KEY", key: "sidetrack.license.key")
        keychain2.setInt(3, key: "sidetrack.trial.downloadsCompleted")
        let manager2 = LicenseManager(keychain: keychain2)
        manager2.deactivate()
        XCTAssertEqual(keychain2.getInt(key: "sidetrack.trial.downloadsCompleted"), 3)
        keychain2.deleteInt(key: "sidetrack.trial.downloadsCompleted")
        keychain2.deleteString(key: "sidetrack.license.key")
    }

    func test_licensedManager_canAlwaysStartDownload() {
        let keychain2 = KeychainHelper(service: testService)
        keychain2.setString("TEST-KEY", key: "sidetrack.license.key")
        // Exhaust trial
        keychain2.setInt(10, key: "sidetrack.trial.downloadsCompleted")
        let manager2 = LicenseManager(keychain: keychain2)
        XCTAssertTrue(manager2.canStartDownload)
        keychain2.deleteString(key: "sidetrack.license.key")
        keychain2.deleteInt(key: "sidetrack.trial.downloadsCompleted")
    }
```

- [ ] **Step 2: Run to confirm compile error on missing methods**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -only-testing:SidetrackTests/LicenseManagerTests \
  2>&1 | grep -E "error:|has no member"
```

- [ ] **Step 3: Add activate and deactivate to LicenseManager**

Replace the `LicenseManager` implementation with:
```swift
import Foundation
import Observation

enum LicenseError: LocalizedError {
    case invalidKey
    case networkUnavailable
    case serverError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidKey: return "Invalid license key. Check your purchase email and try again."
        case .networkUnavailable: return "Couldn't connect to Paddle. Check your internet connection and try again."
        case .serverError(let code): return "Activation failed (error \(code)). Please contact support."
        }
    }
}

@Observable
final class LicenseManager {
    static let shared = LicenseManager()

    private let keychain: KeychainHelper
    private let trialLimit = 5
    private let trialCounterKey = "sidetrack.trial.downloadsCompleted"
    private let licenseKeyName = "sidetrack.license.key"

    private(set) var isLicensed: Bool = false

    var trialRemaining: Int {
        max(0, trialLimit - (keychain.getInt(key: trialCounterKey) ?? 0))
    }

    var canStartDownload: Bool {
        isLicensed || trialRemaining > 0
    }

    var storedKeyObfuscated: String? {
        guard let key = keychain.getString(key: licenseKeyName), key.count >= 8 else { return nil }
        let first = key.prefix(4)
        let last = key.suffix(4)
        let middle = String(repeating: "•", count: key.count - 8)
        return "\(first)\(middle)\(last)"
    }

    init(keychain: KeychainHelper = KeychainHelper()) {
        self.keychain = keychain
        self.isLicensed = keychain.getString(key: licenseKeyName) != nil
    }

    func recordCompletedDownload() {
        guard !isLicensed else { return }
        let current = keychain.getInt(key: trialCounterKey) ?? 0
        keychain.setInt(current + 1, key: trialCounterKey)
    }

    func activate(key: String) async throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LicenseError.invalidKey }

        // Call Paddle's license verification API.
        // For Paddle Billing: verify via transactions API.
        // Reference: https://developer.paddle.com/api-reference/overview
        // Replace the URL and body with the correct Paddle Billing endpoint
        // once your Paddle account is set up and you have a price/product ID.
        let url = URL(string: "https://api.paddle.com/licenses/verify")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["license_code": trimmed])
        request.timeoutInterval = 10

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw LicenseError.networkUnavailable
        }

        guard let http = response as? HTTPURLResponse else {
            throw LicenseError.networkUnavailable
        }
        guard http.statusCode == 200 else {
            if http.statusCode == 404 || http.statusCode == 422 {
                throw LicenseError.invalidKey
            }
            throw LicenseError.serverError(http.statusCode)
        }

        // If we reach here, the key is valid.
        keychain.setString(trimmed, key: licenseKeyName)
        isLicensed = true
    }

    func deactivate() {
        keychain.deleteString(key: licenseKeyName)
        isLicensed = false
    }
}
```

- [ ] **Step 4: Run all LicenseManager tests**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -only-testing:SidetrackTests/LicenseManagerTests \
  2>&1 | grep -E "passed|failed|error:"
```
Expected: all 12 tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/Managers/LicenseManager.swift \
        Sidetrack/SidetrackTests/LicenseManagerTests.swift
git commit -m "feat: add license activation and deactivation to LicenseManager"
```

---

### Task 4: Gate DownloadManager on license state

**Files:**
- Modify: `Sidetrack/Sidetrack/Managers/DownloadManager.swift`

- [ ] **Step 1: Add the gate to startDownload and record in completeItem**

In `Sidetrack/Sidetrack/Managers/DownloadManager.swift`, modify `startDownload`:
```swift
func startDownload(url: URL, suggestedFilename: String? = nil) {
    guard LicenseManager.shared.canStartDownload else {
        NotificationCenter.default.post(name: .showPaywall, object: nil)
        return
    }
    let filename = suggestedFilename ?? (url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent)
    let item = DownloadItem(url: url, filename: filename)
    items.insert(item, at: 0)
    let task = session.downloadTask(with: url)
    taskMap[task.taskIdentifier] = item.id
    task.resume()
}
```

In `completeItem`, add after `items[idx].localURL = localURL`:
```swift
LicenseManager.shared.recordCompletedDownload()
```

- [ ] **Step 2: Add the Notification.Name extension**

At the bottom of `DownloadManager.swift`, add:
```swift
extension Notification.Name {
    static let showPaywall = Notification.Name("com.daedafusion.Sidetrack.showPaywall")
}
```

- [ ] **Step 3: Verify existing tests still pass**

```bash
cd Sidetrack
xcodebuild test -project Sidetrack.xcodeproj -scheme Sidetrack \
  -only-testing:SidetrackTests/DownloadManagerTests \
  2>&1 | grep -E "passed|failed|error:"
```
Expected: all existing DownloadManager tests pass.

- [ ] **Step 4: Commit**

```bash
git add Sidetrack/Sidetrack/Managers/DownloadManager.swift
git commit -m "feat: gate startDownload on license state, record trial usage"
```

---

### Task 5: Create LicenseSheet UI

**Files:**
- Create: `Sidetrack/Sidetrack/UI/LicenseSheet.swift`
- Modify: `Sidetrack/Sidetrack/UI/PopoverView.swift`

- [ ] **Step 1: Create LicenseSheet**

`Sidetrack/Sidetrack/UI/LicenseSheet.swift`:
```swift
import SwiftUI

struct LicenseSheet: View {
    @State private var manager = LicenseManager.shared
    @State private var showKeyEntry = false
    @State private var keyInput = ""
    @State private var isActivating = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    private let paddleCheckoutURL = URL(string: "https://sidetrack.timeheart.org/pricing")!
    private let licenseRecoveryURL = URL(string: "https://sidetrack.timeheart.org/license-recovery")!

    var body: some View {
        VStack(spacing: 20) {
            if !showKeyEntry {
                paywallView
            } else {
                keyEntryView
            }
        }
        .padding(24)
        .frame(width: 340)
    }

    private var paywallView: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)

            Text("Trial Complete")
                .font(.headline)

            Text("You've used your 5 free downloads.\nSidetrack is a one-time purchase.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Buy Sidetrack") {
                NSWorkspace.shared.open(paddleCheckoutURL)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button("I already bought it") {
                showKeyEntry = true
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
    }

    private var keyEntryView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter License Key")
                .font(.headline)

            Text("Your license key was emailed after purchase.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            TextField("XXXX-XXXX-XXXX-XXXX", text: $keyInput)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .disabled(isActivating)

            if let error = errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Back") {
                    showKeyEntry = false
                    errorMessage = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

                Spacer()

                Button("Recover license") {
                    NSWorkspace.shared.open(licenseRecoveryURL)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

                if isActivating {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 20, height: 20)
                } else {
                    Button("Activate") {
                        Task { await activateKey() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func activateKey() async {
        isActivating = true
        errorMessage = nil
        do {
            try await manager.activate(key: keyInput)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isActivating = false
    }
}
```

- [ ] **Step 2: Wire the paywall notification in PopoverView**

In `Sidetrack/Sidetrack/UI/PopoverView.swift`, add `@State` and `onReceive`:

```swift
struct PopoverView: View {
    @State private var manager = DownloadManager.shared
    @State private var settings = AppSettings.shared
    @State private var showingLicense = false      // add this

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            itemList
            Divider()
            footer
        }
        .frame(width: 300)
        .sheet(isPresented: $showingLicense) {     // add this
            LicenseSheet()
        }
        .onReceive(NotificationCenter.default.publisher(for: .showPaywall)) { _ in  // add this
            showingLicense = true
        }
    }
    // ... rest unchanged
```

- [ ] **Step 3: Build to verify no errors**

```bash
cd Sidetrack
xcodebuild build -project Sidetrack.xcodeproj -scheme Sidetrack -configuration Debug \
  2>&1 | grep -E "error:|BUILD SUCCEEDED"
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 4: Commit**

```bash
git add Sidetrack/Sidetrack/UI/LicenseSheet.swift \
        Sidetrack/Sidetrack/UI/PopoverView.swift
git commit -m "feat: add LicenseSheet paywall UI and wire paywall notification"
```

---

### Task 6: Add License section to SettingsView

**Files:**
- Modify: `Sidetrack/Sidetrack/UI/SettingsView.swift`

- [ ] **Step 1: Read the current SettingsView**

Read `Sidetrack/Sidetrack/UI/SettingsView.swift` to understand the current structure before editing.

- [ ] **Step 2: Add license section**

Add `@State private var licenseManager = LicenseManager.shared` and a `licenseSection` computed property, then add it to the `Form` in `body`:

```swift
// Add to existing SettingsView:
@State private var licenseManager = LicenseManager.shared
@State private var showingLicenseSheet = false

// New computed property:
private var licenseSection: some View {
    Section("License") {
        if licenseManager.isLicensed {
            HStack {
                Text("Status")
                Spacer()
                Text("Licensed")
                    .foregroundStyle(.green)
            }
            if let key = licenseManager.storedKeyObfuscated {
                HStack {
                    Text("Key")
                    Spacer()
                    Text(key)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            Button("Deactivate License") {
                licenseManager.deactivate()
            }
            .foregroundStyle(.red)
        } else {
            HStack {
                Text("Trial")
                Spacer()
                Text("\(licenseManager.trialRemaining) downloads remaining")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Buy Sidetrack") {
                    NSWorkspace.shared.open(URL(string: "https://sidetrack.timeheart.org/pricing")!)
                }
                Spacer()
                Button("Enter License Key") {
                    showingLicenseSheet = true
                }
            }
        }
    }
    .sheet(isPresented: $showingLicenseSheet) {
        LicenseSheet()
    }
}
```

Add `licenseSection` to the Form body after the existing sections.

- [ ] **Step 3: Build to verify**

```bash
cd Sidetrack
xcodebuild build -project Sidetrack.xcodeproj -scheme Sidetrack -configuration Debug \
  2>&1 | grep -E "error:|BUILD SUCCEEDED"
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 4: Commit**

```bash
git add Sidetrack/Sidetrack/UI/SettingsView.swift
git commit -m "feat: add license status and management section to SettingsView"
```

---

### Task 7: Add TelemetryDeck

**Files:**
- Modify: `Sidetrack/Sidetrack.xcodeproj` (via Xcode UI — SPM)
- Modify: `Sidetrack/Sidetrack/Info.plist`
- Modify: `Sidetrack/Sidetrack/AppDelegate.swift`
- Modify: `Sidetrack/Sidetrack/Managers/DownloadManager.swift`
- Modify: `Sidetrack/Sidetrack/Managers/LicenseManager.swift`
- Modify: `Sidetrack/Sidetrack/UI/LicenseSheet.swift`

- [ ] **Step 1: Add TelemetryDeck package in Xcode**

In Xcode → File → Add Package Dependencies:
- URL: `https://github.com/TelemetryDeck/SwiftClient`
- Version rule: Up to Next Major
- Add `TelemetryDeck` library to the `Sidetrack` target (not the test target)

- [ ] **Step 2: Add TelemetryDeck App ID to Info.plist**

In `Sidetrack/Sidetrack/Info.plist`, add (get the App ID from your TelemetryDeck dashboard after creating the app there):
```xml
<key>TelemetryDeckAppID</key>
<string>YOUR_TELEMETRYDECK_APP_ID</string>
```

- [ ] **Step 3: Generate a persistent user identifier in LicenseManager**

Add to `LicenseManager.swift` (the `init` and a new property):
```swift
private let userIDKey = "sidetrack.telemetry.userID"

var telemetryUserID: String {
    if let existing = keychain.getString(key: userIDKey) { return existing }
    let new = UUID().uuidString
    keychain.setString(new, key: userIDKey)
    return new
}
```

- [ ] **Step 4: Initialize TelemetryDeck in AppDelegate**

In `Sidetrack/Sidetrack/AppDelegate.swift`:
```swift
import AppKit
import SwiftUI
import UserNotifications
import Sparkle
import TelemetryDeck

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppSettings.shared.startAccessingDownloadFolder()
        NotificationManager.shared.requestPermission()
        UNUserNotificationCenter.current().delegate = self
        statusBarController = StatusBarController()

        // TelemetryDeck
        if let appID = Bundle.main.object(forInfoDictionaryKey: "TelemetryDeckAppID") as? String {
            let config = TelemetryDeck.Config(appID: appID)
            TelemetryDeck.initialize(config: config)
            TelemetryDeck.signal("app.launched",
                customerUserId: LicenseManager.shared.telemetryUserID)
        }

        if let urlString = CommandLine.arguments.dropFirst().first,
           let url = URL(string: urlString),
           url.scheme == "https" || url.scheme == "http" {
            Task { await URLRouter.route(url) }
        }
    }
    // ... rest unchanged
```

- [ ] **Step 5: Add signals to DownloadManager**

In `Sidetrack/Sidetrack/Managers/DownloadManager.swift`:

In `startDownload`, after the license gate (when download proceeds):
```swift
TelemetryDeck.signal("download.started",
    customerUserId: LicenseManager.shared.telemetryUserID)
```

In the guard (when blocked):
```swift
guard LicenseManager.shared.canStartDownload else {
    TelemetryDeck.signal("trial.gateHit",
        customerUserId: LicenseManager.shared.telemetryUserID)
    NotificationCenter.default.post(name: .showPaywall, object: nil)
    return
}
```

In `completeItem`, after `recordCompletedDownload()`:
```swift
TelemetryDeck.signal("download.completed",
    customerUserId: LicenseManager.shared.telemetryUserID)
```

In `failItem`, after setting status:
```swift
TelemetryDeck.signal("download.failed",
    customerUserId: LicenseManager.shared.telemetryUserID)
```

- [ ] **Step 6: Add signals to LicenseManager**

In `activate(key:)`, after `isLicensed = true`:
```swift
TelemetryDeck.signal("license.activated",
    customerUserId: telemetryUserID)
```

In `deactivate()`, before `isLicensed = false`:
```swift
TelemetryDeck.signal("license.deactivated",
    customerUserId: telemetryUserID)
```

- [ ] **Step 7: Add signals to LicenseSheet**

In `LicenseSheet.swift`, in `paywallView`:
```swift
// Add .onAppear to the VStack in paywallView:
.onAppear {
    TelemetryDeck.signal("paywall.shown",
        customerUserId: LicenseManager.shared.telemetryUserID)
}
```

In the "Buy Sidetrack" button action:
```swift
TelemetryDeck.signal("paywall.buyTapped",
    customerUserId: LicenseManager.shared.telemetryUserID)
NSWorkspace.shared.open(paddleCheckoutURL)
```

- [ ] **Step 8: Build to verify**

```bash
cd Sidetrack
xcodebuild build -project Sidetrack.xcodeproj -scheme Sidetrack -configuration Debug \
  2>&1 | grep -E "error:|BUILD SUCCEEDED"
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 9: Verify signals appear in TelemetryDeck dashboard**

Run the app in debug mode, trigger a download, check the TelemetryDeck dashboard within a few minutes. You should see `app.launched` and `download.started` signals.

- [ ] **Step 10: Commit**

```bash
git add Sidetrack/Sidetrack/AppDelegate.swift \
        Sidetrack/Sidetrack/Managers/DownloadManager.swift \
        Sidetrack/Sidetrack/Managers/LicenseManager.swift \
        Sidetrack/Sidetrack/UI/LicenseSheet.swift \
        Sidetrack/Sidetrack/Info.plist \
        Sidetrack/Sidetrack.xcodeproj/
git commit -m "feat: integrate TelemetryDeck with full signal vocabulary"
```
