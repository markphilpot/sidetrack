import Foundation

// URLRouter is a namespace — no state, no singleton.
// Dispatch logic lives in SidetrackApp.swift (Task 6) once DownloadManager
// and BrowserWindowController exist.
enum URLRouter {

    // MARK: - Public API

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

// STUBS — remove when Tasks 4 and 9 are complete
final class DownloadManager {
    static let shared = DownloadManager()
    func startDownload(url: URL) {}
}
enum BrowserWindowController {
    static func open(_ url: URL) {}
}
