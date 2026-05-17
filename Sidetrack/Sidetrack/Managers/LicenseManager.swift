import Foundation
import Observation

@Observable
final class LicenseManager {
    static let shared = LicenseManager()

    private let keychain: KeychainHelper
    private let trialLimit = 5
    private let trialKey = "sidetrack.trial.downloadsCompleted"
    private let licenseKey = "sidetrack.license.key"

    private(set) var isLicensed: Bool = false

    var trialRemaining: Int {
        max(0, trialLimit - (keychain.getInt(key: trialKey) ?? 0))
    }

    var canStartDownload: Bool {
        isLicensed || trialRemaining > 0
    }

    init(keychain: KeychainHelper = KeychainHelper()) {
        self.keychain = keychain
        self.isLicensed = keychain.getString(key: licenseKey) != nil
    }

    func recordCompletedDownload() {
        guard !isLicensed else { return }
        let current = keychain.getInt(key: trialKey) ?? 0
        keychain.setInt(current + 1, key: trialKey)
    }
}
