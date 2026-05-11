import Foundation
import Observation

@Observable
final class AppSettings {
    static let shared = AppSettings()

    private let defaults: UserDefaults

    var downloadFolder: URL {
        get {
            // Try security-scoped bookmark first
            if let data = defaults.data(forKey: Keys.downloadFolderBookmark) {
                var stale = false
                if let resolved = try? URL(
                    resolvingBookmarkData: data,
                    options: .withSecurityScope,
                    relativeTo: nil,
                    bookmarkDataIsStale: &stale
                ) {
                    return resolved
                }
            }
            // Fall back to plain path (used in tests and when bookmark creation fails)
            if let path = defaults.string(forKey: Keys.downloadFolderPath) {
                return URL(fileURLWithPath: path)
            }
            return Self.defaultDownloadsFolder
        }
        set {
            // Security-scoped bookmark for sandboxed production use (requires user-granted access)
            if let bookmark = try? newValue.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                defaults.set(bookmark, forKey: Keys.downloadFolderBookmark)
            }
            // Always persist path as fallback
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

    var notificationsEnabled: Bool {
        get { defaults.object(forKey: Keys.notificationsEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.notificationsEnabled) }
    }

    // Starts security-scoped access for the stored custom folder (call at launch)
    func startAccessingDownloadFolder() {
        _ = downloadFolder.startAccessingSecurityScopedResource()
    }

    func stopAccessingDownloadFolder() {
        downloadFolder.stopAccessingSecurityScopedResource()
    }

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
        static let notificationsEnabled = "notificationsEnabled"
    }
}
