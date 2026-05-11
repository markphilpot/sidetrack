import Foundation

// URLRouter is a namespace — no state, no singleton.
// Dispatch logic lives in SidetrackApp.swift (Task 6) once DownloadManager
// and BrowserWindowController exist.
enum URLRouter {

    // MARK: - Public API

    static func route(_ url: URL) async {
        let (contentType, suggestedFilename) = await headRequestHeaders(url)
        if hasFileExtension(url) || (contentType.map(isFileLikeContentType) ?? false) {
            await MainActor.run {
                DownloadManager.shared.startDownload(url: url, suggestedFilename: suggestedFilename)
            }
        } else {
            await MainActor.run {
                BrowserWindowController.open(url)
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

    static func filename(fromContentDisposition header: String) -> String? {
        let params = header.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        var plain: String?
        for param in params {
            if param.lowercased().hasPrefix("filename*=") {
                let value = String(param.dropFirst("filename*=".count)).trimmingCharacters(in: .whitespaces)
                // RFC 5987: charset'language'encoded-value
                let parts = value.split(separator: "'", maxSplits: 2, omittingEmptySubsequences: false)
                if parts.count == 3, let decoded = String(parts[2]).removingPercentEncoding, !decoded.isEmpty {
                    return decoded
                }
            } else if param.lowercased().hasPrefix("filename=") {
                var value = String(param.dropFirst("filename=".count)).trimmingCharacters(in: .whitespaces)
                if value.hasPrefix("\"") && value.hasSuffix("\"") {
                    value = String(value.dropFirst().dropLast())
                }
                if !value.isEmpty { plain = value }
            }
        }
        return plain
    }

    // MARK: - Private

    private static func headRequestHeaders(_ url: URL) async -> (contentType: String?, filename: String?) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return (nil, nil) }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")
        let filename = http.value(forHTTPHeaderField: "Content-Disposition")
            .flatMap { Self.filename(fromContentDisposition: $0) }
        return (contentType, filename)
    }
}
