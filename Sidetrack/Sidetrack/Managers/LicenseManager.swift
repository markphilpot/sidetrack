import Foundation
import Observation
import TelemetryDeck

enum LicenseError: LocalizedError {
    case invalidKey
    case networkUnavailable
    case serverError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidKey: return "Invalid license key. Check your purchase email and try again."
        case .networkUnavailable: return "Couldn't connect to Paddle. Check your internet connection and try again."
        case .serverError(let code): return "Activation failed (error \(code)). Please contact support."
        }
    }
}

@Observable
final class LicenseManager {
    static let shared = LicenseManager()

    private let keychain: KeychainHelper
    private let licensingEnabled: Bool
    private let trialLimit = 5
    private let trialCounterKey = "sidetrack.trial.downloadsCompleted"
    private let licenseKeyName = "sidetrack.license.key"
    private let userIDKey = "sidetrack.telemetry.userID"

    var telemetryUserID: String {
        if let existing = keychain.getString(key: userIDKey) { return existing }
        let new = UUID().uuidString
        keychain.setString(new, key: userIDKey)
        return new
    }

    private(set) var isLicensed: Bool = false

    var trialRemaining: Int {
        max(0, trialLimit - (keychain.getInt(key: trialCounterKey) ?? 0))
    }

    var canStartDownload: Bool {
        guard licensingEnabled else { return true }
        return isLicensed || trialRemaining > 0
    }

    var storedKeyObfuscated: String? {
        guard let key = keychain.getString(key: licenseKeyName), key.count >= 8 else { return nil }
        let first = key.prefix(4)
        let last = key.suffix(4)
        let middle = String(repeating: "•", count: key.count - 8)
        return "\(first)\(middle)\(last)"
    }

    init(keychain: KeychainHelper = KeychainHelper(),
         licensingEnabled: Bool = FeatureFlags.licensingEnabled) {
        self.keychain = keychain
        self.licensingEnabled = licensingEnabled
        self.isLicensed = keychain.getString(key: licenseKeyName) != nil
    }

    func recordCompletedDownload() {
        guard !isLicensed else { return }
        let current = keychain.getInt(key: trialCounterKey) ?? 0
        keychain.setInt(current + 1, key: trialCounterKey)
    }

    func activate(key: String) async throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LicenseError.invalidKey }
        guard !isLicensed else { return }

        // Paddle Billing license verification endpoint.
        // Replace URL/body with the correct endpoint once Paddle account is set up.
        let url = URL(string: "https://api.paddle.com/licenses/verify")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            request.httpBody = try JSONEncoder().encode(["license_code": trimmed])
        } catch {
            throw LicenseError.invalidKey
        }
        request.timeoutInterval = 10

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw LicenseError.networkUnavailable
        }

        guard let http = response as? HTTPURLResponse else {
            throw LicenseError.networkUnavailable
        }
        guard http.statusCode == 200 else {
            if http.statusCode == 404 || http.statusCode == 422 {
                throw LicenseError.invalidKey
            }
            throw LicenseError.serverError(http.statusCode)
        }

        _ = data  // Response body unused; server 200 is sufficient proof.
        keychain.setString(trimmed, key: licenseKeyName)
        isLicensed = true
        TelemetryDeck.signal("license.activated", customUserID: telemetryUserID)
    }

    func deactivate() {
        TelemetryDeck.signal("license.deactivated", customUserID: telemetryUserID)
        keychain.deleteString(key: licenseKeyName)
        isLicensed = false
    }

#if DEBUG
    func debugResetTrial() {
        _ = keychain.deleteInt(key: trialCounterKey)
    }

    func debugExhaustTrial() {
        _ = keychain.setInt(trialLimit, key: trialCounterKey)
    }

    func debugActivate(key: String = "DEBUG-0000-0000-0001") {
        _ = keychain.setString(key, key: licenseKeyName)
        isLicensed = true
    }
#endif
}
