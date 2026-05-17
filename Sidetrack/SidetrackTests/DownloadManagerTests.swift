import XCTest
@testable import Sidetrack

final class DownloadManagerTests: XCTestCase {

    private func freshManager() -> DownloadManager {
        let isolatedKeychain = KeychainHelper(service: "com.daedafusion.Sidetrack.tests.\(UUID().uuidString)")
        let isolatedLicense = LicenseManager(keychain: isolatedKeychain)
        return DownloadManager(
            defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!,
            licenseManager: isolatedLicense
        )
    }

    func test_startDownload_addsItemToList() {
        let manager = freshManager()
        let url = URL(string: "https://example.com/photo.jpg")!
        manager.startDownload(url: url)
        XCTAssertEqual(manager.items.count, 1)
        XCTAssertEqual(manager.items[0].url, url)
        XCTAssertEqual(manager.items[0].filename, "photo.jpg")
        XCTAssertEqual(manager.items[0].status, .queued)
    }

    func test_startDownload_insertsAtFront() {
        let manager = freshManager()
        manager.startDownload(url: URL(string: "https://example.com/a.jpg")!)
        manager.startDownload(url: URL(string: "https://example.com/b.jpg")!)
        XCTAssertEqual(manager.items[0].filename, "b.jpg")
        XCTAssertEqual(manager.items[1].filename, "a.jpg")
    }

    func test_historyPruning_capsAt50() {
        let manager = freshManager()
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

    func test_startDownload_suggestedFilenameOverridesURL() {
        let manager = freshManager()
        let url = URL(string: "https://nyaa.si/download/123456.torrent")!
        manager.startDownload(url: url, suggestedFilename: "Some.Show.S01E01.torrent")
        XCTAssertEqual(manager.items[0].filename, "Some.Show.S01E01.torrent")
    }

    func test_startDownload_fallsBackToURLWhenNoSuggestion() {
        let manager = freshManager()
        let url = URL(string: "https://nyaa.si/download/123456.torrent")!
        manager.startDownload(url: url)
        XCTAssertEqual(manager.items[0].filename, "123456.torrent")
    }

    func test_taskIdentifier_tracksItem() {
        let manager = freshManager()
        let url = URL(string: "https://example.com/photo.jpg")!
        manager.startDownload(url: url)
        let id = manager.items[0].id
        XCTAssertNotNil(manager.taskIdentifier(for: id))
    }
}
