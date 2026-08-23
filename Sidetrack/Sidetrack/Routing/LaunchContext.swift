import AppKit

/// Why the app was launched. Only `.normal` shows the main window —
/// a login-item launch and a URL handoff both stay invisible.
enum LaunchContext: Equatable {
    case normal
    case login
    case url

    // Four-character codes as hex literals; the Carbon constants bridge in as Int.
    private static let openApplication = AEEventID(0x6F617070)    // 'oapp'
    private static let openDocuments = AEEventID(0x6F646F63)      // 'odoc'
    private static let getURL = AEEventID(0x4755524C)             // 'GURL'
    private static let propData = AEKeyword(0x70726474)           // 'prdt' keyAEPropData
    private static let launchedAsLogInItem = OSType(0x6C67696E)   // 'lgin'

    /// Anything unrecognized is `.normal`: showing a window the user did not ask for
    /// is recoverable, showing none when they double-clicked the app is not.
    static func classify(_ event: NSAppleEventDescriptor?,
                         hasURLArgument: Bool = false) -> LaunchContext {
        if hasURLArgument { return .url }
        guard let event else { return .normal }

        switch event.eventID {
        case openApplication:
            let isLogInItem = event.paramDescriptor(forKeyword: propData)?
                .enumCodeValue == launchedAsLogInItem
            return isLogInItem ? .login : .normal
        case openDocuments, getURL:
            return .url
        default:
            return .normal
        }
    }
}
