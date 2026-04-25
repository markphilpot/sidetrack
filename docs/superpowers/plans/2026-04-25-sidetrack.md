# Sidetrack Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Sidetrack, a macOS 14+ menu bar app that silently intercepts URLs from OpenIn and either downloads files or opens them in a minimal browser.

**Architecture:** NSStatusItem + NSPopover (AppKit anchor, SwiftUI views inside). URLRouter dispatches URLs to DownloadManager (file downloads) or BrowserWindowController (web pages). `@Observable` classes drive all UI state reactively.

**Tech Stack:** Swift 5.9+, SwiftUI, AppKit, WebKit, URLSession, UserNotifications, ServiceManagement (SMAppService), Observation

---

## File Map

```
Sidetrack/
├── SidetrackApp.swift                  # @main App struct, onOpenURL → URLRouter
├── AppDelegate.swift                   # NSApplicationDelegateAdaptor, lifecycle setup
├── Models/
│   ├── DownloadItem.swift              # DownloadItem struct + DownloadStatus enum
│   └── AppSettings.swift              # @Observable AppSettings singleton + bookmark logic
├── Managers/
│   ├── DownloadManager.swift           # @Observable queue + URLSession + history (50 items)
│   ├── DownloadSessionDelegate.swift   # NSObject URLSessionDownloadDelegate (separate from @Observable)
│   └── NotificationManager.swift      # UNUserNotificationCenter wrapper
├── Routing/
│   └── URLRouter.swift                # Extension check → HEAD request → dispatch
└── UI/
    ├── StatusBarController.swift      # NSStatusItem + NSPopover + icon animation
    ├── PopoverView.swift              # SwiftUI popover root (header + list + footer)
    ├── DownloadRowView.swift          # SwiftUI single DownloadItem row
    ├── BrowserWindowController.swift  # NSWindowController + WKWebView + NSToolbar
    └── SettingsView.swift             # SwiftUI settings form (folder picker + login toggle)

SidetrackTests/
├── URLRouterTests.swift
├── DownloadManagerTests.swift
└── AppSettingsTests.swift
```

---

## Task 1: Xcode Project Scaffolding (Manual — perform these steps in Xcode)

**This task has no code files — it sets up the Xcode project skeleton. Every subsequent task assumes this is complete.**

- [ ] **Step 1: Create the project**

  Open Xcode. File → New → Project… (⌘⇧N).

  - Platform tab: **macOS**
  - Template: **App** (not Document App, not Command Line Tool)
  - Click **Next**
  - Fill in:
    - Product Name: `Sidetrack`
    - Team: *(your Apple Developer team)*
    - Organization Identifier: `com.daedafusion` *(or your own)*
    - Bundle Identifier: auto-fills as `com.daedafusion.Sidetrack`
    - Interface: **SwiftUI**
    - Language: **Swift**
    - Uncheck **Use Core Data**
    - Uncheck **Include Tests** *(we add the test target manually below)*
  - Click **Next**
  - In the file panel, navigate to `/Users/mphilpot/projects/github.com/markphilpot/system-menu-browser`
  - **⚠️ Uncheck "Create Git repository on my Mac"** — a git repo already exists here
  - Click **Create**

- [ ] **Step 2: Set deployment target to macOS 14**

  - Click the blue **Sidetrack** project icon at the top of the Project Navigator
  - Under **TARGETS**, select **Sidetrack**
  - Click the **General** tab
  - Under **Minimum Deployments**, change macOS to **14.0**

- [ ] **Step 3: Configure the app as a menu bar agent (hides Dock icon)**

  - Select the **Sidetrack** target → **Info** tab
  - In the "Custom macOS Application Target Properties" table, hover over any row and click **+**
  - Add key: `Application is agent (UIElement)` → Type: **Boolean** → Value: **YES**
  - Add another key: `LSApplicationCategoryType` → Type: **String** → Value: `public.app-category.utilities`

- [ ] **Step 4: Register http and https URL types**

  - Still on the **Info** tab, scroll down to **URL Types**
  - Click **+** to add a URL Type entry:
    - Identifier: `com.daedafusion.Sidetrack`
    - URL Schemes: `http`
    - Role: **Viewer**
  - Click **+** again to add a second entry:
    - Identifier: `com.daedafusion.Sidetrack`
    - URL Schemes: `https`
    - Role: **Viewer**

  > After adding both, right-click `Info.plist` in the Project Navigator → **Open As → Source Code** and verify the file contains a `CFBundleURLTypes` array with both `http` and `https` entries. If the Info.plist is not visible as a file, go to the **Info** tab of the target — Xcode 15+ manages it there.

- [ ] **Step 5: Configure sandbox entitlements**

  - Select the **Sidetrack** target → **Signing & Capabilities** tab
  - The **App Sandbox** capability is already listed by default for macOS apps
  - Within App Sandbox, configure:
    - **Network** section: check ✓ **Outgoing Connections (Client)**
    - **File Access** section:
      - **Downloads Folder** → **Read/Write**
      - **User Selected File** → **Read/Write**

  > This creates/updates `Sidetrack.entitlements`. Verify it looks like:
  > ```xml
  > <key>com.apple.security.app-sandbox</key><true/>
  > <key>com.apple.security.network.client</key><true/>
  > <key>com.apple.security.files.downloads.read-write</key><true/>
  > <key>com.apple.security.files.user-selected.read-write</key><true/>
  > ```

- [ ] **Step 6: Delete ContentView.swift**

  - In the Project Navigator, right-click `ContentView.swift` → **Delete** → **Move to Trash**

- [ ] **Step 7: Stub SidetrackApp.swift so the project builds**

  Open `SidetrackApp.swift` and replace all content with:

  ```swift
  import SwiftUI

  @main
  struct SidetrackApp: App {
      var body: some Scene {
          Settings { EmptyView() }
      }
  }
  ```

  Press **⌘B** — the project must build with no errors before continuing.

- [ ] **Step 8: Add the Unit Test target**

  - **File → New → Target…**
  - Under macOS, select **Unit Testing Bundle**
  - Product Name: `SidetrackTests`
  - Team: *(same as main target)*
  - Target to be Tested: **Sidetrack**
  - Click **Finish** → in the "Activate scheme?" prompt, click **Activate**
  - Delete the auto-generated `SidetrackTests.swift` file (Move to Trash)

- [ ] **Step 9: Create source groups**

  In the Project Navigator, right-click the **Sidetrack** source group (yellow folder) and create these sub-groups:
  - `Models`
  - `Managers`
  - `Routing`
  - `UI`

  Also right-click the **SidetrackTests** group and create:
  - (leave flat for now — tests added per-task)

- [ ] **Step 10: Final build check**

  Press **⌘B**. The project should compile cleanly. The app does nothing yet — that's expected.

---

## Task 2: Data Models

**Files:**
- Create: `Sidetrack/Models/DownloadItem.swift`
- Create: `Sidetrack/Models/AppSettings.swift`
- Create: `SidetrackTests/AppSettingsTests.swift`

- [ ] **Step 1: Write the AppSettings test (failing)**

  In Xcode: File → New → File → Swift File, save as `SidetrackTests/AppSettingsTests.swift`.

  ```swift
  import XCTest
  @testable import Sidetrack

  final class AppSettingsTests: XCTestCase {
      var settings: AppSettings!

      override func setUp() {
          super.setUp()
          // Use a fresh UserDefaults suite to avoid polluting real prefs
          let suite = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
          settings = AppSettings(defaults: suite)
      }

      func test_defaultDownloadFolder_isDownloadsDirectory() {
          let expected = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
          XCTAssertEqual(settings.downloadFolder, expected)
      }

      func test_defaultStartOnLogin_isFalse() {
          XCTAssertFalse(settings.startOnLogin)
      }

      func test_persistsDownloadFolder() {
          let newFolder = URL(fileURLWithPath: "/tmp/test-downloads")
          settings.downloadFolder = newFolder
          XCTAssertEqual(settings.downloadFolder, newFolder)
      }

      func test_persistsStartOnLogin() {
          settings.startOnLogin = true
          XCTAssertTrue(settings.startOnLogin)
      }
  }
  ```

- [ ] **Step 2: Run tests — verify they fail**

  Product → Test (⌘U). Expected: compile error ("cannot find type AppSettings").

- [ ] **Step 3: Create DownloadItem.swift**

  File → New → File → Swift File, save in `Sidetrack/Models/DownloadItem.swift` under the **Models** group.

  ```swift
  import Foundation

  enum DownloadStatus: Codable {
      case queued
      case downloading
      case done
      case failed
  }

  struct DownloadItem: Identifiable, Codable {
      let id: UUID
      let url: URL
      let filename: String
      var status: DownloadStatus
      var progress: Double        // 0.0 – 1.0
      var bytesReceived: Int64
      var totalBytes: Int64?      // nil until Content-Length is known
      let startedAt: Date
      var completedAt: Date?
      var localURL: URL?
      var errorMessage: String?

      init(url: URL, filename: String) {
          self.id = UUID()
          self.url = url
          self.filename = filename
          self.status = .queued
          self.progress = 0
          self.bytesReceived = 0
          self.totalBytes = nil
          self.startedAt = Date()
      }
  }
  ```

- [ ] **Step 4: Create AppSettings.swift**

  File → New → File → Swift File, save in `Sidetrack/Models/AppSettings.swift`.

  ```swift
  import Foundation
  import Observation

  @Observable
  final class AppSettings {
      static let shared = AppSettings()

      private let defaults: UserDefaults

      var downloadFolder: URL {
          get {
              guard let data = defaults.data(forKey: Keys.downloadFolderBookmark) else {
                  return Self.defaultDownloadsFolder
              }
              var stale = false
              guard let resolved = try? URL(
                  resolvingBookmarkData: data,
                  options: .withSecurityScope,
                  relativeTo: nil,
                  bookmarkDataIsStale: &stale
              ) else {
                  return Self.defaultDownloadsFolder
              }
              return resolved
          }
          set {
              guard let bookmark = try? newValue.bookmarkData(
                  options: .withSecurityScope,
                  includingResourceValuesForKeys: nil,
                  relativeTo: nil
              ) else { return }
              defaults.set(bookmark, forKey: Keys.downloadFolderBookmark)
              defaults.set(newValue.path, forKey: Keys.downloadFolderPath)
          }
      }

      var downloadFolderBookmark: Data? {
          defaults.data(forKey: Keys.downloadFolderBookmark)
      }

      var startOnLogin: Bool {
          get { defaults.bool(forKey: Keys.startOnLogin) }
          set { defaults.set(newValue, forKey: Keys.startOnLogin) }
      }

      // Starts security-scoped access for the stored custom folder (call at launch)
      func startAccessingDownloadFolder() {
          downloadFolder.startAccessingSecurityScopedResource()
      }

      func stopAccessingDownloadFolder() {
          downloadFolder.stopAccessingSecurityScopedResource()
      }

      // resolvedDownloadFolder: returns the folder URL with security scope active
      func resolvedDownloadFolder() -> URL {
          downloadFolder
      }

      private static var defaultDownloadsFolder: URL {
          FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
      }

      // Designated init used by tests (custom UserDefaults suite)
      init(defaults: UserDefaults = .standard) {
          self.defaults = defaults
      }

      private enum Keys {
          static let downloadFolderBookmark = "downloadFolderBookmark"
          static let downloadFolderPath = "downloadFolderPath"
          static let startOnLogin = "startOnLogin"
      }
  }
  ```

  > **Note on security-scoped bookmarks:** The `downloadFolder` getter resolves a stored security-scoped bookmark. The bookmark is only created after the user picks a folder via NSOpenPanel (Task 10). Until then, the getter falls back to `~/Downloads`, which doesn't need a bookmark because the sandbox entitlement grants access to it directly.

- [ ] **Step 5: Run tests — verify they pass**

  ⌘U. All four AppSettings tests should pass.

---

## Task 3: URL Router

**Files:**
- Create: `Sidetrack/Routing/URLRouter.swift`
- Create: `SidetrackTests/URLRouterTests.swift`

- [ ] **Step 1: Write the URLRouter tests (failing)**

  File → New → File → Swift File, save as `SidetrackTests/URLRouterTests.swift`.

  ```swift
  import XCTest
  @testable import Sidetrack

  final class URLRouterTests: XCTestCase {

      func test_extensionDetection_jpg() {
          XCTAssertTrue(URLRouter.hasFileExtension(URL(string: "https://example.com/photo.jpg")!))
      }

      func test_extensionDetection_pdf() {
          XCTAssertTrue(URLRouter.hasFileExtension(URL(string: "https://example.com/doc.pdf")!))
      }

      func test_extensionDetection_zip() {
          XCTAssertTrue(URLRouter.hasFileExtension(URL(string: "https://example.com/archive.zip")!))
      }

      func test_extensionDetection_noExtension() {
          XCTAssertFalse(URLRouter.hasFileExtension(URL(string: "https://example.com/page")!))
      }

      func test_extensionDetection_trailingSlash() {
          XCTAssertFalse(URLRouter.hasFileExtension(URL(string: "https://example.com/")!))
      }

      func test_extensionDetection_noPath() {
          XCTAssertFalse(URLRouter.hasFileExtension(URL(string: "https://example.com")!))
      }

      func test_filename_fromSimplePath() {
          XCTAssertEqual(URLRouter.filename(for: URL(string: "https://example.com/photo.jpg")!), "photo.jpg")
      }

      func test_filename_fromNestedPath() {
          XCTAssertEqual(URLRouter.filename(for: URL(string: "https://example.com/gallery/summer/sunset.png")!), "sunset.png")
      }

      func test_isFileLikeContentType_image() {
          XCTAssertTrue(URLRouter.isFileLikeContentType("image/jpeg"))
          XCTAssertTrue(URLRouter.isFileLikeContentType("image/png"))
      }

      func test_isFileLikeContentType_pdf() {
          XCTAssertTrue(URLRouter.isFileLikeContentType("application/pdf"))
      }

      func test_isFileLikeContentType_html() {
          XCTAssertFalse(URLRouter.isFileLikeContentType("text/html"))
          XCTAssertFalse(URLRouter.isFileLikeContentType("text/html; charset=utf-8"))
      }

      func test_isFileLikeContentType_plainText() {
          XCTAssertFalse(URLRouter.isFileLikeContentType("text/plain"))
      }
  }
  ```

- [ ] **Step 2: Run tests — verify they fail**

  ⌘U. Expected: compile error ("cannot find URLRouter").

- [ ] **Step 3: Create URLRouter.swift**

  File → New → File → Swift File, save in `Sidetrack/Routing/URLRouter.swift`.

  ```swift
  import Foundation

  // URLRouter is a namespace — no state, no singleton.
  // Dispatch logic lives in SidetrackApp.swift (Task 6) once DownloadManager
  // and BrowserWindowController exist.
  enum URLRouter {

      // MARK: - Public API

      /// Entry point: routes a URL to the download manager or browser.
      /// Called from SidetrackApp.onOpenURL.
      static func route(_ url: URL) async {
          if hasFileExtension(url) {
              await MainActor.run {
                  DownloadManager.shared.startDownload(url: url)
              }
          } else {
              let contentType = await headRequestContentType(url)
              if let ct = contentType, isFileLikeContentType(ct) {
                  await MainActor.run {
                      DownloadManager.shared.startDownload(url: url)
                  }
              } else {
                  await MainActor.run {
                      BrowserWindowController.open(url)
                  }
              }
          }
      }

      // MARK: - Helpers (internal for testing)

      static func hasFileExtension(_ url: URL) -> Bool {
          let lastComponent = url.lastPathComponent
          guard !lastComponent.isEmpty, lastComponent != "/" else { return false }
          let ext = (lastComponent as NSString).pathExtension
          return !ext.isEmpty
      }

      static func filename(for url: URL) -> String {
          url.lastPathComponent
      }

      static func isFileLikeContentType(_ contentType: String) -> Bool {
          let lower = contentType.lowercased()
          let filePrefixes = ["image/", "video/", "audio/", "application/pdf",
                              "application/zip", "application/octet-stream",
                              "application/x-", "application/vnd."]
          let htmlTypes = ["text/html", "text/plain", "text/xml",
                           "application/xhtml", "application/json"]
          for html in htmlTypes {
              if lower.hasPrefix(html) { return false }
          }
          for prefix in filePrefixes {
              if lower.hasPrefix(prefix) { return true }
          }
          return false
      }

      // MARK: - Private

      private static func headRequestContentType(_ url: URL) async -> String? {
          var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
          request.httpMethod = "HEAD"
          guard let (_, response) = try? await URLSession.shared.data(for: request),
                let http = response as? HTTPURLResponse else { return nil }
          return http.value(forHTTPHeaderField: "Content-Type")
      }
  }
  ```

- [ ] **Step 4: Run tests — verify they pass**

  ⌘U. All URLRouter tests should pass. The `route(_:)` method references `DownloadManager` and `BrowserWindowController` which don't exist yet — that's fine, these tests don't call `route(_:)`.

  > If you get compile errors about missing `DownloadManager` or `BrowserWindowController`, add these stubs temporarily at the bottom of `URLRouter.swift` to unblock compilation (remove them in Tasks 4 and 9):
  > ```swift
  > // STUBS — remove when real implementations are added
  > // final class DownloadManager { static let shared = DownloadManager()
  > //     func startDownload(url: URL) {} }
  > // enum BrowserWindowController { static func open(_ url: URL) {} }
  > ```

---

## Task 4: Download Manager

**Files:**
- Create: `Sidetrack/Managers/DownloadManager.swift`
- Create: `Sidetrack/Managers/DownloadSessionDelegate.swift`
- Create: `SidetrackTests/DownloadManagerTests.swift`

- [ ] **Step 1: Write the DownloadManager tests (failing)**

  File → New → File → Swift File, save as `SidetrackTests/DownloadManagerTests.swift`.

  ```swift
  import XCTest
  @testable import Sidetrack

  final class DownloadManagerTests: XCTestCase {

      func test_startDownload_addsItemToList() {
          let manager = DownloadManager()
          let url = URL(string: "https://example.com/photo.jpg")!
          manager.startDownload(url: url)
          XCTAssertEqual(manager.items.count, 1)
          XCTAssertEqual(manager.items[0].url, url)
          XCTAssertEqual(manager.items[0].filename, "photo.jpg")
          XCTAssertEqual(manager.items[0].status, .queued)
      }

      func test_startDownload_insertsAtFront() {
          let manager = DownloadManager()
          manager.startDownload(url: URL(string: "https://example.com/a.jpg")!)
          manager.startDownload(url: URL(string: "https://example.com/b.jpg")!)
          XCTAssertEqual(manager.items[0].filename, "b.jpg")
          XCTAssertEqual(manager.items[1].filename, "a.jpg")
      }

      func test_historyPruning_capsAt50() {
          let manager = DownloadManager()
          // Insert 50 completed items newest-first (matching startDownload ordering)
          for i in 0..<50 {
              var item = DownloadItem(url: URL(string: "https://example.com/\(i).jpg")!, filename: "\(i).jpg")
              item.status = .done
              manager.items.insert(item, at: 0)
          }
          // items = [49.jpg, 48.jpg, ..., 0.jpg]
          var extra = DownloadItem(url: URL(string: "https://example.com/extra.jpg")!, filename: "extra.jpg")
          extra.status = .done
          manager.appendAndPrune(extra)
          // appendAndPrune inserts at front → [extra.jpg, 49.jpg, ..., 0.jpg] (51 items)
          // pruneHistory: prefix(50) keeps [extra.jpg, 49.jpg, ..., 1.jpg], drops 0.jpg
          XCTAssertEqual(manager.items.count, 50)
          XCTAssertEqual(manager.items.first?.filename, "extra.jpg")
          XCTAssertNil(manager.items.first(where: { $0.filename == "0.jpg" })) // oldest was pruned
      }

      func test_taskIdentifier_tracksItem() {
          let manager = DownloadManager()
          let url = URL(string: "https://example.com/photo.jpg")!
          manager.startDownload(url: url)
          let id = manager.items[0].id
          XCTAssertNotNil(manager.taskIdentifier(for: id))
      }
  }
  ```

- [ ] **Step 2: Run tests — verify they fail**

  ⌘U. Expected: compile error ("cannot find DownloadManager").

- [ ] **Step 3: Create DownloadSessionDelegate.swift**

  File → New → File → Swift File, save in `Sidetrack/Managers/DownloadSessionDelegate.swift`.

  ```swift
  import Foundation

  // Separate NSObject subclass for URLSession delegate — @Observable cannot subclass NSObject cleanly.
  final class DownloadSessionDelegate: NSObject, URLSessionDownloadDelegate {
      weak var manager: DownloadManager?

      func urlSession(
          _ session: URLSession,
          downloadTask: URLSessionDownloadTask,
          didWriteData bytesWritten: Int64,
          totalBytesWritten: Int64,
          totalBytesExpectedToWrite: Int64
      ) {
          let taskID = downloadTask.taskIdentifier
          let total = totalBytesExpectedToWrite == NSURLSessionTransferSizeUnknown
              ? nil : totalBytesExpectedToWrite
          let progress = (total ?? 0) > 0
              ? Double(totalBytesWritten) / Double(total!)
              : 0.0

          DispatchQueue.main.async { [weak self] in
              self?.manager?.updateProgress(
                  taskIdentifier: taskID,
                  bytesReceived: totalBytesWritten,
                  totalBytes: total,
                  progress: progress
              )
          }
      }

      func urlSession(
          _ session: URLSession,
          downloadTask: URLSessionDownloadTask,
          didFinishDownloadingTo location: URL
      ) {
          let taskID = downloadTask.taskIdentifier
          guard let manager else { return }

          let destination = AppSettings.shared.resolvedDownloadFolder()
          guard let itemID = manager.itemID(forTaskIdentifier: taskID),
                let item = manager.items.first(where: { $0.id == itemID }) else { return }

          let destURL = destination.appendingPathComponent(item.filename)

          // Check available disk space
          let fileSize = (try? location.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
          if let available = try? destination.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity,
             available < fileSize {
              DispatchQueue.main.async {
                  manager.failItem(id: itemID, message: "Not enough disk space")
              }
              return
          }

          do {
              // Remove existing file if present
              if FileManager.default.fileExists(atPath: destURL.path) {
                  try FileManager.default.removeItem(at: destURL)
              }
              try FileManager.default.moveItem(at: location, to: destURL)
              DispatchQueue.main.async {
                  manager.completeItem(id: itemID, localURL: destURL)
              }
          } catch {
              DispatchQueue.main.async {
                  manager.failItem(id: itemID, message: error.localizedDescription)
              }
          }
      }

      func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
          guard let error, let manager else { return }
          let taskID = task.taskIdentifier
          let message = error.localizedDescription
          DispatchQueue.main.async {
              manager.failItemByTask(taskIdentifier: taskID, message: message)
          }
      }
  }
  ```

- [ ] **Step 4: Create DownloadManager.swift**

  File → New → File → Swift File, save in `Sidetrack/Managers/DownloadManager.swift`.

  ```swift
  import Foundation
  import Observation

  @Observable
  final class DownloadManager {
      static let shared = DownloadManager()

      var items: [DownloadItem] = []

      private var session: URLSession!
      private let delegate: DownloadSessionDelegate
      // Maps URLSessionTask.taskIdentifier → DownloadItem.id
      private var taskMap: [Int: UUID] = [:]

      private static let historyKey = "downloadHistory"
      private static let maxHistory = 50

      init() {
          delegate = DownloadSessionDelegate()
          let config = URLSessionConfiguration.default
          session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
          delegate.manager = self
          loadHistory()
      }

      // MARK: - Public

      func startDownload(url: URL) {
          let filename = url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent
          let item = DownloadItem(url: url, filename: filename)
          items.insert(item, at: 0)
          let task = session.downloadTask(with: url)
          taskMap[task.taskIdentifier] = item.id
          task.resume()
      }

      // MARK: - Delegate callbacks (called on main thread by DownloadSessionDelegate)

      func updateProgress(taskIdentifier: Int, bytesReceived: Int64, totalBytes: Int64?, progress: Double) {
          guard let id = taskMap[taskIdentifier],
                let idx = items.firstIndex(where: { $0.id == id }) else { return }
          items[idx].status = .downloading
          items[idx].bytesReceived = bytesReceived
          items[idx].totalBytes = totalBytes
          items[idx].progress = progress
      }

      func completeItem(id: UUID, localURL: URL) {
          guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
          items[idx].status = .done
          items[idx].progress = 1.0
          items[idx].completedAt = Date()
          items[idx].localURL = localURL
          removeTaskMapEntry(for: id)
          persistHistory()
          NotificationManager.shared.sendSuccess(filename: items[idx].filename, localURL: localURL)
      }

      func failItem(id: UUID, message: String) {
          guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
          items[idx].status = .failed
          items[idx].errorMessage = message
          removeTaskMapEntry(for: id)
          NotificationManager.shared.sendFailure(filename: items[idx].filename)
      }

      func failItemByTask(taskIdentifier: Int, message: String) {
          guard let id = taskMap[taskIdentifier] else { return }
          failItem(id: id, message: message)
      }

      // MARK: - Test helpers (internal visibility)

      func appendAndPrune(_ item: DownloadItem) {
          items.insert(item, at: 0)  // consistent with startDownload (newest at front)
          pruneHistory()
      }

      func itemID(forTaskIdentifier taskIdentifier: Int) -> UUID? {
          taskMap[taskIdentifier]
      }

      func taskIdentifier(for itemID: UUID) -> Int? {
          taskMap.first(where: { $0.value == itemID })?.key
      }

      // MARK: - Active downloads computed

      var activeCount: Int {
          items.filter { $0.status == .queued || $0.status == .downloading }.count
      }

      // MARK: - Private

      private func removeTaskMapEntry(for id: UUID) {
          taskMap = taskMap.filter { $0.value != id }
      }

      private func pruneHistory() {
          let completed = items.filter { $0.status == .done || $0.status == .failed }
          let active = items.filter { $0.status == .queued || $0.status == .downloading }
          if completed.count > Self.maxHistory {
              let pruned = Array(completed.prefix(Self.maxHistory))
              items = active + pruned
          }
      }

      private func persistHistory() {
          pruneHistory()
          let completed = items.filter { $0.status == .done || $0.status == .failed }
          if let data = try? JSONEncoder().encode(completed) {
              UserDefaults.standard.set(data, forKey: Self.historyKey)
          }
      }

      private func loadHistory() {
          guard let data = UserDefaults.standard.data(forKey: Self.historyKey),
                let history = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return }
          items = history
      }
  }
  ```

- [ ] **Step 5: Run tests — verify they pass**

  ⌘U. All four DownloadManager tests should pass.

---

## Task 5: Notification Manager

**Files:**
- Create: `Sidetrack/Managers/NotificationManager.swift`

*(No unit tests — UNUserNotificationCenter cannot be meaningfully unit-tested without mocking the system framework.)*

- [ ] **Step 1: Create NotificationManager.swift**

  File → New → File → Swift File, save in `Sidetrack/Managers/NotificationManager.swift`.

  ```swift
  import Foundation
  import UserNotifications

  final class NotificationManager {
      static let shared = NotificationManager()

      private init() {}

      func requestPermission() {
          UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
      }

      func sendSuccess(filename: String, localURL: URL) {
          let content = UNMutableNotificationContent()
          content.title = "Download Complete"
          content.body = filename
          content.sound = .default
          // "Open File" action via userInfo — handled in AppDelegate
          content.userInfo = ["localURL": localURL.path]

          let category = UNNotificationCategory(
              identifier: "DOWNLOAD_SUCCESS",
              actions: [
                  UNNotificationAction(identifier: "OPEN_FILE", title: "Open File", options: .foreground)
              ],
              intentIdentifiers: [],
              options: []
          )
          UNUserNotificationCenter.current().setNotificationCategories([category])
          content.categoryIdentifier = "DOWNLOAD_SUCCESS"

          deliver(content, id: "success-\(UUID().uuidString)")
      }

      func sendFailure(filename: String) {
          let content = UNMutableNotificationContent()
          content.title = "Download Failed"
          content.body = filename
          content.sound = .defaultCritical
          deliver(content, id: "failure-\(UUID().uuidString)")
      }

      private func deliver(_ content: UNMutableNotificationContent, id: String) {
          let request = UNNotificationRequest(
              identifier: id,
              content: content,
              trigger: nil  // deliver immediately
          )
          UNUserNotificationCenter.current().add(request)
      }
  }
  ```

---

## Task 6: App Entry Point & AppDelegate

**Files:**
- Modify: `Sidetrack/SidetrackApp.swift`
- Create: `Sidetrack/AppDelegate.swift`

- [ ] **Step 1: Create AppDelegate.swift**

  File → New → File → Swift File, save as `Sidetrack/AppDelegate.swift`.

  ```swift
  import AppKit
  import UserNotifications

  final class AppDelegate: NSObject, NSApplicationDelegate {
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
  ```

- [ ] **Step 2: Update SidetrackApp.swift**

  Replace the contents of `Sidetrack/SidetrackApp.swift`:

  ```swift
  import SwiftUI

  @main
  struct SidetrackApp: App {
      @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

      var body: some Scene {
          Settings { EmptyView() }
              .onOpenURL { url in
                  Task { await URLRouter.route(url) }
              }
      }
  }
  ```

- [ ] **Step 3: Build and verify (⌘B)**

  The project must compile. The app still has no visible behavior because `StatusBarController` doesn't exist yet — add a temporary stub if needed:

  ```swift
  // Temporary stub in AppDelegate.swift — remove in Task 7
  // final class StatusBarController { init() {} }
  ```

---

## Task 7: Status Bar Controller

**Files:**
- Create: `Sidetrack/UI/StatusBarController.swift`

*(Remove the StatusBarController stub from AppDelegate.swift once this file exists.)*

- [ ] **Step 1: Create StatusBarController.swift**

  File → New → File → Swift File, save in `Sidetrack/UI/StatusBarController.swift`.

  ```swift
  import AppKit
  import SwiftUI

  final class StatusBarController {
      private var statusItem: NSStatusItem
      private var popover: NSPopover
      private var eventMonitor: Any?
      private var animationTimer: Timer?

      // Icon names — set in Assets.xcassets (see note below)
      private static let idleIconName = "MenuBarIcon"
      private static let activeIconName = "MenuBarIconActive"

      init() {
          popover = NSPopover()
          popover.contentSize = NSSize(width: 300, height: 400)
          popover.behavior = .transient
          popover.contentViewController = NSHostingController(rootView: PopoverView())

          statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
          if let button = statusItem.button {
              button.image = NSImage(named: Self.idleIconName) ?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Sidetrack")
              button.image?.isTemplate = true
              button.action = #selector(togglePopover)
              button.target = self
          }

          // Close popover when clicking outside
          eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
              if self?.popover.isShown == true {
                  self?.closePopover()
              }
          }

          // Observe active download count to animate icon
          observeDownloadActivity()
      }

      deinit {
          if let monitor = eventMonitor {
              NSEvent.removeMonitor(monitor)
          }
          animationTimer?.invalidate()
      }

      // MARK: - Popover toggle

      @objc private func togglePopover() {
          if popover.isShown {
              closePopover()
          } else {
              openPopover()
          }
      }

      private func openPopover() {
          guard let button = statusItem.button else { return }
          popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
          popover.contentViewController?.view.window?.makeKey()
      }

      private func closePopover() {
          popover.performClose(nil)
      }

      // MARK: - Icon animation

      func openSettingsWindow() {
          SettingsWindowController.shared.showWindow(nil)
          NSApp.activate(ignoringOtherApps: true)
      }

      private func observeDownloadActivity() {
          // Re-evaluate icon state whenever items change.
          // Using a polling timer is acceptable for a menu bar icon — no user-visible latency.
          animationTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
              self?.updateIcon()
          }
      }

      private var pulseState = false

      private func updateIcon() {
          let active = DownloadManager.shared.activeCount
          guard let button = statusItem.button else { return }

          if active > 0 {
              pulseState.toggle()
              // Pulse between two brightness levels for a subtle animation
              let alpha: CGFloat = pulseState ? 1.0 : 0.5
              if let img = NSImage(named: Self.idleIconName) ?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil) {
                  let tinted = img.copy() as! NSImage
                  button.alphaValue = alpha
                  button.image = tinted
              }
          } else {
              button.alphaValue = 1.0
              button.image = NSImage(named: Self.idleIconName) ?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Sidetrack")
          }
          button.image?.isTemplate = true
      }
  }
  ```

  > **Icon assets:** In `Assets.xcassets`, create an image set named `MenuBarIcon`. Import your railroad track SVG/PNG at 1x (18×18 px), 2x (36×36 px), and 3x (54×54 px). In the image set attributes, set **Render As** to **Template Image**. The `isTemplate = true` call in code ensures macOS inverts the icon automatically for light/dark mode.

---

## Task 8: Popover Views

**Files:**
- Create: `Sidetrack/UI/PopoverView.swift`
- Create: `Sidetrack/UI/DownloadRowView.swift`

- [ ] **Step 1: Create DownloadRowView.swift**

  File → New → File → Swift File, save in `Sidetrack/UI/DownloadRowView.swift`.

  ```swift
  import SwiftUI

  struct DownloadRowView: View {
      let item: DownloadItem

      var body: some View {
          VStack(alignment: .leading, spacing: 4) {
              HStack {
                  Text(item.filename)
                      .font(.system(size: 12, weight: .medium))
                      .lineLimit(1)
                      .truncationMode(.middle)
                  Spacer()
                  statusIcon
              }

              switch item.status {
              case .queued:
                  Text("Queued")
                      .font(.system(size: 10))
                      .foregroundStyle(.secondary)

              case .downloading:
                  VStack(alignment: .leading, spacing: 2) {
                      ProgressView(value: item.progress)
                          .progressViewStyle(.linear)
                      HStack {
                          Text(bytesLabel)
                              .font(.system(size: 10))
                              .foregroundStyle(.secondary)
                          Spacer()
                          if let eta = estimatedTimeLabel {
                              Text(eta)
                                  .font(.system(size: 10))
                                  .foregroundStyle(.secondary)
                          }
                      }
                  }

              case .done:
                  HStack {
                      Text(completedSizeLabel)
                      Text("·")
                      Text(timeAgoLabel)
                  }
                  .font(.system(size: 10))
                  .foregroundStyle(.secondary)

              case .failed:
                  Text(item.errorMessage ?? "Download failed")
                      .font(.system(size: 10))
                      .foregroundStyle(.red)
              }
          }
          .padding(.vertical, 4)
          .contentShape(Rectangle())
          .onTapGesture {
              if item.status == .done, let localURL = item.localURL {
                  NSWorkspace.shared.activateFileViewerSelecting([localURL])
              }
          }
      }

      // MARK: - Subviews

      private var statusIcon: some View {
          Group {
              switch item.status {
              case .queued:
                  Image(systemName: "clock")
                      .foregroundStyle(.secondary)
              case .downloading:
                  ProgressView()
                      .scaleEffect(0.6)
                      .frame(width: 14, height: 14)
              case .done:
                  Image(systemName: "checkmark.circle.fill")
                      .foregroundStyle(.green)
              case .failed:
                  Image(systemName: "exclamationmark.circle.fill")
                      .foregroundStyle(.red)
              }
          }
          .font(.system(size: 12))
      }

      // MARK: - Labels

      private var bytesLabel: String {
          let received = ByteCountFormatter.string(fromByteCount: item.bytesReceived, countStyle: .file)
          if let total = item.totalBytes {
              let t = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
              return "\(received) / \(t)"
          }
          return received
      }

      private var completedSizeLabel: String {
          ByteCountFormatter.string(fromByteCount: item.bytesReceived, countStyle: .file)
      }

      private var estimatedTimeLabel: String? {
          nil  // Future: calculate from progress rate
      }

      private var timeAgoLabel: String {
          guard let completed = item.completedAt else { return "" }
          let formatter = RelativeDateTimeFormatter()
          formatter.unitsStyle = .abbreviated
          return formatter.localizedString(for: completed, relativeTo: Date())
      }
  }
  ```

- [ ] **Step 2: Create PopoverView.swift**

  File → New → File → Swift File, save in `Sidetrack/UI/PopoverView.swift`.

  ```swift
  import SwiftUI

  struct PopoverView: View {
      @State private var manager = DownloadManager.shared
      @State private var settings = AppSettings.shared

      var body: some View {
          VStack(spacing: 0) {
              header
              Divider()
              itemList
              Divider()
              footer
          }
          .frame(width: 300)
      }

      // MARK: - Header

      private var header: some View {
          HStack {
              Text("Sidetrack")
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
                      .frame(maxWidth: .infinity, minHeight: 80)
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
                  .frame(maxHeight: 320)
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

              Button("Settings…") {
                  SettingsWindowController.shared.showWindow(nil)
                  NSApp.activate(ignoringOtherApps: true)
              }
              .buttonStyle(.plain)
              .font(.system(size: 11))

              Button("Quit") {
                  NSApp.terminate(nil)
              }
              .buttonStyle(.plain)
              .font(.system(size: 11))
              .foregroundStyle(.secondary)
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
      }
  }
  ```

  > **Build check:** ⌘B. `SettingsWindowController` doesn't exist yet — add a temporary stub if needed:
  > ```swift
  > // Temporary stub — remove in Task 10
  > // final class SettingsWindowController {
  > //     static let shared = SettingsWindowController()
  > //     func showWindow(_ sender: Any?) {} }
  > ```

---

## Task 9: Browser Window

**Files:**
- Create: `Sidetrack/UI/BrowserWindowController.swift`

- [ ] **Step 1: Create BrowserWindowController.swift**

  File → New → File → Swift File, save in `Sidetrack/UI/BrowserWindowController.swift`.

  ```swift
  import AppKit
  import WebKit

  final class BrowserWindowController: NSWindowController, WKNavigationDelegate {
      private var webView: WKWebView!
      private var toolbar: NSToolbar!
      private var backButton: NSToolbarItem!
      private var forwardButton: NSToolbarItem!
      private var reloadStopButton: NSToolbarItem!
      private var urlLabel: NSTextField!
      private var isLoading = false

      // Opens a URL in a new browser window. Each call creates a new independent window.
      static func open(_ url: URL) {
          let controller = BrowserWindowController(url: url)
          controller.showWindow(nil)
          NSApp.activate(ignoringOtherApps: true)
      }

      private convenience init(url: URL) {
          let window = NSWindow(
              contentRect: NSRect(x: 0, y: 0, width: 1024, height: 768),
              styleMask: [.titled, .closable, .miniaturizable, .resizable],
              backing: .buffered,
              defer: false
          )
          window.title = url.host ?? "Sidetrack Browser"
          window.center()
          self.init(window: window)
          setupWebView()
          setupToolbar()
          load(url)
      }

      // MARK: - Setup

      private func setupWebView() {
          webView = WKWebView(frame: .zero)
          webView.navigationDelegate = self
          webView.translatesAutoresizingMaskIntoConstraints = false
          window?.contentView?.addSubview(webView)
          NSLayoutConstraint.activate([
              webView.topAnchor.constraint(equalTo: window!.contentView!.topAnchor),
              webView.leadingAnchor.constraint(equalTo: window!.contentView!.leadingAnchor),
              webView.trailingAnchor.constraint(equalTo: window!.contentView!.trailingAnchor),
              webView.bottomAnchor.constraint(equalTo: window!.contentView!.bottomAnchor)
          ])
      }

      private func setupToolbar() {
          toolbar = NSToolbar(identifier: "BrowserToolbar")
          toolbar.delegate = self
          toolbar.displayMode = .iconOnly
          window?.toolbar = toolbar
          window?.toolbarStyle = .unified
      }

      private func load(_ url: URL) {
          webView.load(URLRequest(url: url))
      }

      // MARK: - WKNavigationDelegate

      func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
          isLoading = true
          updateURLBar(webView.url)
          updateReloadStopButton()
          updateNavButtons()
          window?.title = webView.url?.host ?? "Sidetrack Browser"
      }

      func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
          isLoading = false
          updateURLBar(webView.url)
          updateReloadStopButton()
          updateNavButtons()
          window?.title = webView.title ?? webView.url?.host ?? "Sidetrack Browser"
      }

      func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
          isLoading = false
          updateReloadStopButton()
      }

      // MARK: - Toolbar actions

      @objc private func goBack() { webView.goBack() }
      @objc private func goForward() { webView.goForward() }
      @objc private func reloadOrStop() {
          if isLoading { webView.stopLoading() } else { webView.reload() }
      }

      // MARK: - Toolbar item updates

      private func updateNavButtons() {
          (toolbar.items.first { $0.itemIdentifier == .back } as? NSToolbarItem)?.isEnabled = webView.canGoBack
          (toolbar.items.first { $0.itemIdentifier == .forward } as? NSToolbarItem)?.isEnabled = webView.canGoForward
      }

      private func updateReloadStopButton() {
          let item = toolbar.items.first { $0.itemIdentifier == .reloadStop }
          let imageName = isLoading ? "xmark" : "arrow.clockwise"
          (item?.view as? NSButton)?.image = NSImage(systemSymbolName: imageName, accessibilityDescription: nil)
      }

      private func updateURLBar(_ url: URL?) {
          urlLabel?.stringValue = url?.absoluteString ?? ""
      }
  }

  // MARK: - NSToolbarDelegate

  extension BrowserWindowController: NSToolbarDelegate {
      func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
          switch itemIdentifier {
          case .back:
              let item = NSToolbarItem(itemIdentifier: .back)
              let button = NSButton(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")!, target: self, action: #selector(goBack))
              button.bezelStyle = .texturedRounded
              item.view = button
              item.isEnabled = false
              return item
          case .forward:
              let item = NSToolbarItem(itemIdentifier: .forward)
              let button = NSButton(image: NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Forward")!, target: self, action: #selector(goForward))
              button.bezelStyle = .texturedRounded
              item.view = button
              item.isEnabled = false
              return item
          case .reloadStop:
              let item = NSToolbarItem(itemIdentifier: .reloadStop)
              let button = NSButton(image: NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Reload")!, target: self, action: #selector(reloadOrStop))
              button.bezelStyle = .texturedRounded
              item.view = button
              return item
          case .urlBar:
              let item = NSToolbarItem(itemIdentifier: .urlBar)
              let label = NSTextField(labelWithString: "")
              label.isEditable = false
              label.isSelectable = true
              label.lineBreakMode = .byTruncatingMiddle
              label.font = NSFont.systemFont(ofSize: 12)
              label.textColor = .secondaryLabelColor
              label.frame = NSRect(x: 0, y: 0, width: 400, height: 22)
              urlLabel = label
              item.view = label
              item.minSize = NSSize(width: 200, height: 22)
              item.maxSize = NSSize(width: 800, height: 22)
              return item
          default:
              return nil
          }
      }

      func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
          [.back, .forward, .reloadStop, .flexibleSpace, .urlBar, .flexibleSpace]
      }

      func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
          [.back, .forward, .reloadStop, .urlBar, .flexibleSpace]
      }
  }

  // MARK: - Toolbar item identifiers

  extension NSToolbarItem.Identifier {
      static let back = NSToolbarItem.Identifier("back")
      static let forward = NSToolbarItem.Identifier("forward")
      static let reloadStop = NSToolbarItem.Identifier("reloadStop")
      static let urlBar = NSToolbarItem.Identifier("urlBar")
  }
  ```

  Remove any `BrowserWindowController` stub from previous tasks.

- [ ] **Step 2: Build check (⌘B)**

  The project must compile. The browser window is not yet reachable from URLRouter until Task 11.

---

## Task 10: Settings Window

**Files:**
- Create: `Sidetrack/UI/SettingsView.swift`
- Modify: `Sidetrack/AppDelegate.swift` — add `SettingsWindowController` nested class

- [ ] **Step 1: Create SettingsView.swift**

  File → New → File → Swift File, save in `Sidetrack/UI/SettingsView.swift`.

  ```swift
  import SwiftUI
  import ServiceManagement

  struct SettingsView: View {
      @State private var settings = AppSettings.shared
      @State private var showFolderError = false
      @State private var folderErrorMessage = ""

      var body: some View {
          Form {
              Section {
                  HStack {
                      Text(settings.resolvedDownloadFolder().path(percentEncoded: false))
                          .font(.system(size: 12))
                          .foregroundStyle(.secondary)
                          .lineLimit(1)
                          .truncationMode(.middle)
                      Spacer()
                      Button("Choose…") {
                          chooseFolder()
                      }
                  }
              } header: {
                  Text("Download Folder")
              }

              Section {
                  Toggle("Start Sidetrack at Login", isOn: Binding(
                      get: { settings.startOnLogin },
                      set: { newValue in
                          setLoginItem(enabled: newValue)
                      }
                  ))
              }
          }
          .formStyle(.grouped)
          .frame(width: 380)
          .padding()
          .alert("Could not set folder", isPresented: $showFolderError) {
              Button("OK") {}
          } message: {
              Text(folderErrorMessage)
          }
      }

      // MARK: - Folder picker

      private func chooseFolder() {
          let panel = NSOpenPanel()
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          panel.allowsMultipleSelection = false
          panel.prompt = "Select"
          panel.message = "Choose a folder for downloaded files"

          guard panel.runModal() == .OK, let url = panel.url else { return }

          // Stop accessing the old folder
          AppSettings.shared.stopAccessingDownloadFolder()

          // Start accessing the new folder and create a security-scoped bookmark
          guard url.startAccessingSecurityScopedResource() else {
              showFolderError = true
              folderErrorMessage = "Permission denied for the selected folder."
              return
          }

          settings.downloadFolder = url
          // Keep access open for the lifetime of the app session
      }

      // MARK: - Login item

      private func setLoginItem(enabled: Bool) {
          do {
              if enabled {
                  try SMAppService.mainApp.register()
              } else {
                  try SMAppService.mainApp.unregister()
              }
              settings.startOnLogin = enabled
          } catch {
              showFolderError = true
              folderErrorMessage = "Could not \(enabled ? "enable" : "disable") login item: \(error.localizedDescription)"
          }
      }
  }
  ```

- [ ] **Step 2: Add SettingsWindowController to AppDelegate.swift**

  Add this class at the bottom of `AppDelegate.swift` (outside the `AppDelegate` class body, in the same file):

  ```swift
  // MARK: - Settings Window

  final class SettingsWindowController: NSWindowController {
      static let shared = SettingsWindowController()

      private init() {
          let window = NSWindow(
              contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
              styleMask: [.titled, .closable],
              backing: .buffered,
              defer: false
          )
          window.title = "Sidetrack Settings"
          window.center()
          window.contentViewController = NSHostingController(rootView: SettingsView())
          super.init(window: window)
      }

      required init?(coder: NSCoder) { fatalError() }
  }
  ```

  Remove any `SettingsWindowController` stub from PopoverView.swift.

- [ ] **Step 3: Build and manually verify Settings**

  ⌘B, then ⌘R. Click the menu bar icon → "Settings…". Confirm:
  - The settings window opens
  - The download folder path displays correctly (should show `~/Downloads`)
  - The "Choose…" button opens a folder picker
  - The login toggle is present

---

## Task 11: Integration & Wiring

**Files:**
- Verify: `Sidetrack/Routing/URLRouter.swift` — remove any stubs, confirm `route(_:)` compiles against real types
- Verify: `Sidetrack/SidetrackApp.swift` — `onOpenURL` wired to `URLRouter.route`

- [ ] **Step 1: Remove stubs and verify URLRouter compiles cleanly**

  Open `URLRouter.swift`. Confirm `route(_:)` references:
  - `DownloadManager.shared.startDownload(url:)` ✓ (Task 4)
  - `BrowserWindowController.open(_:)` ✓ (Task 9)

  Delete any stub classes that were added temporarily to keep the project building.

- [ ] **Step 2: End-to-end manual test — file download**

  Build and run: ⌘R

  Open Terminal and simulate a URL open event:
  ```bash
  open "https://www.w3.org/WAI/WCAG21/Techniques/pdf/PDF1/table-complex.pdf"
  ```
  Wait — macOS will ask which app to open http/https URLs with if Sidetrack isn't the default. Instead, use `NSWorkspace` directly from a scratch Xcode playground, or configure OpenIn to route a test URL to Sidetrack.

  The easiest manual test: in Xcode's scheme editor, add a URL to launch arguments:
  - Product → Scheme → Edit Scheme → Run → Arguments
  - Add launch argument: `https://upload.wikimedia.org/wikipedia/commons/4/47/PNG_transparency_demonstration_1.png`

  Run the app (⌘R). Expected:
  - Menu bar icon appears
  - PNG URL is immediately dispatched to DownloadManager (has `.png` extension)
  - Popover shows the download item with a progress bar
  - File appears in ~/Downloads
  - Success notification fires

- [ ] **Step 3: End-to-end manual test — browser window**

  In scheme launch arguments, change the URL to: `https://apple.com`

  Run: ⌘R. Expected:
  - No file extension → HEAD request fires → `text/html` → BrowserWindowController opens
  - Browser window shows apple.com with working back/forward/reload controls

- [ ] **Step 4: Remove launch argument after testing**

  Product → Scheme → Edit Scheme → Run → Arguments → remove the test URL.

---

## Task 12: Icon Animation & Badge Count

**Files:**
- Modify: `Sidetrack/UI/StatusBarController.swift`

*(The animation timer from Task 7 already pulses the icon. This task adds the download count badge overlay.)*

- [ ] **Step 1: Add badge overlay rendering to StatusBarController**

  Replace the `updateIcon()` method in `StatusBarController.swift` with this version that overlays a count badge:

  ```swift
  private func updateIcon() {
      let active = DownloadManager.shared.activeCount
      guard let button = statusItem.button else { return }

      let baseImage = NSImage(named: Self.idleIconName)
          ?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Sidetrack")!

      if active > 0 {
          pulseState.toggle()
          let composed = badgedImage(base: baseImage, count: active, dimmed: pulseState)
          button.image = composed
          button.image?.isTemplate = false  // Must be false when we draw custom colors
      } else {
          button.image = baseImage
          button.image?.isTemplate = true
      }
  }

  private func badgedImage(base: NSImage, count: Int, dimmed: Bool) -> NSImage {
      let size = NSSize(width: 22, height: 22)
      let image = NSImage(size: size)
      image.lockFocus()

      // Draw base icon (tinted for dark/light via template rendering)
      let baseRect = NSRect(origin: .zero, size: size)
      base.draw(in: baseRect, from: .zero, operation: .sourceOver, fraction: dimmed ? 0.5 : 1.0)

      // Draw count badge (top-right corner)
      let badgeSize: CGFloat = 10
      let badgeOrigin = NSPoint(x: size.width - badgeSize, y: size.height - badgeSize)
      let badgeRect = NSRect(origin: badgeOrigin, size: NSSize(width: badgeSize, height: badgeSize))

      NSColor.systemRed.setFill()
      let badgePath = NSBezierPath(ovalIn: badgeRect)
      badgePath.fill()

      if count < 10 {
          let attrs: [NSAttributedString.Key: Any] = [
              .font: NSFont.boldSystemFont(ofSize: 7),
              .foregroundColor: NSColor.white
          ]
          let str = "\(count)" as NSString
          let strSize = str.size(withAttributes: attrs)
          let strOrigin = NSPoint(
              x: badgeOrigin.x + (badgeSize - strSize.width) / 2,
              y: badgeOrigin.y + (badgeSize - strSize.height) / 2
          )
          str.draw(at: strOrigin, withAttributes: attrs)
      }

      image.unlockFocus()
      return image
  }
  ```

- [ ] **Step 2: Manual test — icon animation**

  ⌘R. Use the scheme launch argument to start a download of a large file (to observe animation):
  ```
  https://speed.hetzner.de/100MB.bin
  ```
  Expected:
  - Menu bar icon pulses (alternating opacity) while downloading
  - Red badge with count "1" appears in top-right of icon
  - Badge disappears and icon returns to static after download completes

---

## Spec Coverage Check

| Spec requirement | Task |
|---|---|
| Menu bar app, no Dock icon | Task 1 (LSUIElement + setActivationPolicy) |
| NSStatusItem + NSPopover | Task 7 |
| URL scheme registration (http/https) | Task 1 |
| URL router: extension check → download | Task 3 |
| URL router: HEAD request fallback | Task 3 |
| DownloadManager with URLSession | Task 4 |
| Live progress + history popover (Option C) | Task 8 |
| Click completed item → reveal in Finder | Task 8 (DownloadRowView) |
| Minimal browser: WKWebView + toolbar | Task 9 |
| Settings: configurable download folder | Task 10 |
| Settings: start on login (SMAppService) | Task 10 |
| Security-scoped bookmark for custom folder | Tasks 2 + 10 |
| Sandbox entitlements | Task 1 |
| UNUserNotificationCenter | Task 5 |
| "Open File" notification action | Tasks 5 + 6 |
| Disk space check before moving file | Task 4 (DownloadSessionDelegate) |
| HEAD failure → browser window fallback | Task 3 |
| Download history capped at 50 items | Task 4 |
| Icon animation during active downloads | Task 12 |
| Badge count on icon | Task 12 |
| Icon flash red on failure | Partial in Task 7 — `updateIcon()` can check for failed items and flash red briefly; extend if needed |
| App name: Sidetrack | Task 1 |
| Icon: railroad track symbol | Task 7 (asset note) |
| macOS 14+ deployment target | Task 1 |
| Mac App Store: app sandbox | Task 1 |
