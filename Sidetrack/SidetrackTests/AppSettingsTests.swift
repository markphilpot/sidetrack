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
