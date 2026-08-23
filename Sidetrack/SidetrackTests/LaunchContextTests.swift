import XCTest
@testable import Sidetrack

final class LaunchContextTests: XCTestCase {

    private func makeEvent(eventID: AEEventID, propData: OSType? = nil) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor.appleEvent(
            withEventClass: AEEventClass(0x61657674), // 'aevt' — kCoreEventClass
            eventID: eventID,
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        if let propData {
            event.setParam(NSAppleEventDescriptor(enumCode: propData),
                           forKeyword: AEKeyword(0x70726474)) // 'prdt' — keyAEPropData
        }
        return event
    }

    func test_plainOpenApplication_isNormal() {
        let event = makeEvent(eventID: AEEventID(0x6F617070)) // 'oapp'
        XCTAssertEqual(LaunchContext.classify(event), .normal)
    }

    func test_loginItemLaunch_isLogin() {
        let event = makeEvent(eventID: AEEventID(0x6F617070),  // 'oapp'
                              propData: OSType(0x6C67696E))    // 'lgin'
        XCTAssertEqual(LaunchContext.classify(event), .login)
    }

    func test_openDocuments_isURL() {
        let event = makeEvent(eventID: AEEventID(0x6F646F63)) // 'odoc'
        XCTAssertEqual(LaunchContext.classify(event), .url)
    }

    func test_getURL_isURL() {
        let event = makeEvent(eventID: AEEventID(0x4755524C)) // 'GURL'
        XCTAssertEqual(LaunchContext.classify(event), .url)
    }

    func test_missingEvent_isNormal() {
        XCTAssertEqual(LaunchContext.classify(nil), .normal)
    }

    func test_urlArgument_overridesEverything() {
        let event = makeEvent(eventID: AEEventID(0x6F617070)) // 'oapp'
        XCTAssertEqual(LaunchContext.classify(event, hasURLArgument: true), .url)
        XCTAssertEqual(LaunchContext.classify(nil, hasURLArgument: true), .url)
    }

    func test_unknownEvent_defaultsToNormal() {
        let event = makeEvent(eventID: AEEventID(0x7A7A7A7A)) // 'zzzz'
        XCTAssertEqual(LaunchContext.classify(event), .normal)
    }
}
