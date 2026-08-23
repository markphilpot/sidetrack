import XCTest
@testable import Sidetrack

@MainActor
final class LicenseManagerTests: XCTestCase {
    var keychain: KeychainHelper!
    var manager: LicenseManager!
    var manager2: LicenseManager?
    var gatedManager: LicenseManager?
    var disabledManager: LicenseManager?
    var enabledManager: LicenseManager?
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
        keychain.deleteString(key: "sidetrack.telemetry.userID")
        manager2 = nil
        gatedManager = nil
        disabledManager = nil
        enabledManager = nil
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
        gatedManager = LicenseManager(keychain: keychain, licensingEnabled: true)
        XCTAssertTrue(gatedManager!.canStartDownload)
    }

    func test_recordCompletedDownload_decrementsRemaining() {
        manager.recordCompletedDownload()
        XCTAssertEqual(manager.trialRemaining, 4)
    }

    func test_canStartDownload_falseAfterFiveDownloads() {
        gatedManager = LicenseManager(keychain: keychain, licensingEnabled: true)
        for _ in 0..<5 { gatedManager!.recordCompletedDownload() }
        XCTAssertFalse(gatedManager!.canStartDownload)
    }

    func test_trialCounter_persistsAcrossManagerInstances() {
        manager.recordCompletedDownload()
        manager.recordCompletedDownload()
        manager2 = LicenseManager(keychain: KeychainHelper(service: testService))
        XCTAssertEqual(manager2?.trialRemaining, 3)
    }

    // MARK: - License activation

    func test_activate_withValidKey_setsIsLicensed() async throws {
        // Tests that a pre-seeded key in Keychain sets isLicensed on init.
        let keychain2 = KeychainHelper(service: testService)
        keychain2.setString("TEST-VALID-KEY", key: "sidetrack.license.key")
        manager2 = LicenseManager(keychain: keychain2)
        XCTAssertTrue(manager2!.isLicensed)
        keychain2.deleteString(key: "sidetrack.license.key")
    }

    func test_deactivate_clearsLicense() {
        keychain.setString("TEST-KEY", key: "sidetrack.license.key")
        manager2 = LicenseManager(keychain: keychain)
        manager2!.deactivate()
        XCTAssertFalse(manager2!.isLicensed)
        XCTAssertNil(keychain.getString(key: "sidetrack.license.key"))
    }

    func test_deactivate_doesNotResetTrialCounter() {
        keychain.setString("TEST-KEY", key: "sidetrack.license.key")
        keychain.setInt(3, key: "sidetrack.trial.downloadsCompleted")
        manager2 = LicenseManager(keychain: keychain)
        manager2!.deactivate()
        XCTAssertEqual(keychain.getInt(key: "sidetrack.trial.downloadsCompleted"), 3)
    }

    func test_licensedManager_canAlwaysStartDownload() {
        keychain.setString("TEST-KEY", key: "sidetrack.license.key")
        keychain.setInt(10, key: "sidetrack.trial.downloadsCompleted")
        manager2 = LicenseManager(keychain: keychain, licensingEnabled: true)
        XCTAssertTrue(manager2!.canStartDownload)
    }

    func test_licensingDisabled_allowsDownloadWithExhaustedTrial() {
        disabledManager = LicenseManager(keychain: keychain, licensingEnabled: false)
        for _ in 0..<5 { disabledManager!.recordCompletedDownload() }
        XCTAssertEqual(disabledManager!.trialRemaining, 0)
        XCTAssertTrue(disabledManager!.canStartDownload)
    }

    func test_licensingEnabled_blocksDownloadWithExhaustedTrial() {
        enabledManager = LicenseManager(keychain: keychain, licensingEnabled: true)
        for _ in 0..<5 { enabledManager!.recordCompletedDownload() }
        XCTAssertFalse(enabledManager!.canStartDownload)
    }

    func test_defaultLicensingFlag_isDisabled() {
        XCTAssertFalse(FeatureFlags.licensingEnabled)
    }
}
