import Foundation
import Observation
import TelemetryDeck

@Observable
final class DownloadManager {
    static let shared = DownloadManager()

    var items: [DownloadItem] = []

    // @ObservationIgnored: these are implementation details, not UI state
    @ObservationIgnored private var session: URLSession!
    @ObservationIgnored private let delegate: DownloadSessionDelegate
    @ObservationIgnored private var taskMap: [Int: UUID] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let licenseManager: LicenseManager

    private static let historyKey = "downloadHistory"
    private static let maxHistory = 50

    init(defaults: UserDefaults = .standard, licenseManager: LicenseManager = .shared) {
        self.defaults = defaults
        self.licenseManager = licenseManager
        delegate = DownloadSessionDelegate()
        let config = URLSessionConfiguration.default
        session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        delegate.manager = self
        loadHistory()
    }

    deinit {
        session.invalidateAndCancel()
    }

    // MARK: - Public

    func startDownload(url: URL, suggestedFilename: String? = nil) {
        guard licenseManager.canStartDownload else {
            TelemetryDeck.signal("trial.gateHit",
                customUserID: licenseManager.telemetryUserID)
            NotificationCenter.default.post(name: .showPaywall, object: nil)
            NotificationManager.shared.sendPaywallReached()
            return
        }
        let filename = suggestedFilename ?? (url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent)
        let item = DownloadItem(url: url, filename: filename)
        items.insert(item, at: 0)
        let task = session.downloadTask(with: url)
        taskMap[task.taskIdentifier] = item.id
        task.resume()
        TelemetryDeck.signal("download.started",
            customUserID: licenseManager.telemetryUserID)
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
        licenseManager.recordCompletedDownload()
        TelemetryDeck.signal("download.completed",
            customUserID: licenseManager.telemetryUserID)
        removeTaskMapEntry(for: id)
        persistHistory()
        NotificationManager.shared.sendSuccess(filename: items[idx].filename, localURL: localURL)
    }

    func failItem(id: UUID, message: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].status = .failed
        items[idx].errorMessage = message
        TelemetryDeck.signal("download.failed",
            customUserID: licenseManager.telemetryUserID)
        removeTaskMapEntry(for: id)
        NotificationManager.shared.sendFailure(filename: items[idx].filename)
    }

    func failItemByTask(taskIdentifier: Int, message: String) {
        guard let id = taskMap[taskIdentifier] else { return }
        failItem(id: id, message: message)
    }

    // MARK: - Test helpers (internal visibility)

    func appendAndPrune(_ item: DownloadItem) {
        items.insert(item, at: 0)
        pruneHistory()
    }

    func itemID(forTaskIdentifier taskIdentifier: Int) -> UUID? {
        taskMap[taskIdentifier]
    }

    func taskIdentifier(for itemID: UUID) -> Int? {
        taskMap.first(where: { $0.value == itemID })?.key
    }

    func clearHistory() {
        items.removeAll { $0.status == .done || $0.status == .failed }
        persistHistory()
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
            defaults.set(data, forKey: Self.historyKey)
        }
    }

    private func loadHistory() {
        guard let data = defaults.data(forKey: Self.historyKey),
              let history = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return }
        items = history
    }
}

extension Notification.Name {
    static let showPaywall = Notification.Name("com.daedafusion.Sidetrack.showPaywall")
    static let quitApp = Notification.Name("com.daedafusion.Sidetrack.quitApp")
}
