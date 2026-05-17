import XCTest
@testable import Sidetrack

final class LicenseManagerTests: XCTestCase {
    var keychain: KeychainHelper!
    let testService = "com.daedafusion.Sidetrack.tests.\(UUID().uuidString)"

    override func setUp() {
        super.setUp()
        keychain = KeychainHelper(service: testService)
    }

    override func tearDown() {
        keychain.deleteString(key: "test.string")
        keychain.deleteInt(key: "test.int")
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
}
