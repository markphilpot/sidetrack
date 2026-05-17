import XCTest
@testable import Sidetrack

@MainActor
final class LicenseManagerTests: XCTestCase {
    var keychain: KeychainHelper!
    var manager: LicenseManager!
    var manager2: LicenseManager?
    let testService = "com.daedafusion.Sidetrack.tests.\(UUID().uuidString)"

    override func setUp() {
        super.setUp()
        keychain = KeychainHelper(service: testService)
        manager = LicenseManager(keychain: keychain)
    }

    override func tearDown() {
        keychain.deleteString(key: "test.string")
        keychain.deleteInt(key: "test.int")
        keychain.deleteInt(key: "sidetrack.trial.downloadsCompleted")
        keychain.deleteString(key: "sidetrack.license.key")
        manager2 = nil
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

    // MARK: - Trial counter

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
        manager2 = LicenseManager(keychain: KeychainHelper(service: testService))
        XCTAssertEqual(manager2?.trialRemaining, 3)
    }
}
