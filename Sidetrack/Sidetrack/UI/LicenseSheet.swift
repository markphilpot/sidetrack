import SwiftUI
import TelemetryDeck

struct LicenseSheet: View {
    @State private var manager = LicenseManager.shared
    @State private var showKeyEntry: Bool
    @State private var keyInput = ""
    @State private var isActivating = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    private let directKeyEntry: Bool
    private let paddleCheckoutURL = URL(string: "https://sidetrack.timeheart.org/pricing")!
    private let licenseRecoveryURL = URL(string: "https://sidetrack.timeheart.org/license-recovery")!

    init(directKeyEntry: Bool = false) {
        self.directKeyEntry = directKeyEntry
        _showKeyEntry = State(initialValue: directKeyEntry)
    }

    var body: some View {
        VStack(spacing: 20) {
            if !showKeyEntry {
                paywallView
            } else {
                keyEntryView
            }
        }
        .padding(24)
        .frame(width: 340)
    }

    private var paywallView: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)

            Text("Trial Complete")
                .font(.headline)

            Text("You've used all 5 of your free downloads.\nSidetrack is a one-time purchase.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Buy Sidetrack") {
                TelemetryDeck.signal("paywall.buyTapped",
                    customUserID: LicenseManager.shared.telemetryUserID)
                NSWorkspace.shared.open(paddleCheckoutURL)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button("I already bought it") {
                showKeyEntry = true
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)

            Button("Quit") {
                NotificationCenter.default.post(name: .quitApp, object: nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .onAppear {
            TelemetryDeck.signal("paywall.shown",
                customUserID: LicenseManager.shared.telemetryUserID)
        }
    }

    private var keyEntryView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter License Key")
                .font(.headline)

            Text("Your license key was emailed after purchase.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            TextField("XXXX-XXXX-XXXX-XXXX", text: $keyInput)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .disabled(isActivating)

            if let error = errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
            }

            HStack {
                if directKeyEntry {
                    Button("Cancel") {
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                } else {
                    Button("Back") {
                        showKeyEntry = false
                        errorMessage = nil
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Recover license") {
                    NSWorkspace.shared.open(licenseRecoveryURL)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

                if isActivating {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 20, height: 20)
                } else {
                    Button("Activate") {
                        Task { await activateKey() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    @MainActor
    private func activateKey() async {
        isActivating = true
        errorMessage = nil
        do {
            try await manager.activate(key: keyInput)
            isActivating = false
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            isActivating = false
        }
    }
}
