import Foundation

enum DownloadStatus: Codable, Equatable {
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
