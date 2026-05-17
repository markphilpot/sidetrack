#if DEBUG
import SwiftUI

struct DebugSettingsView: View {
    @State private var licenseManager = LicenseManager.shared

    var body: some View {
        Form {
            Section("State") {
                HStack {
                    Text("Licensed")
                    Spacer()
                    Text(licenseManager.isLicensed ? "Yes" : "No")
                        .foregroundStyle(licenseManager.isLicensed ? .green : .secondary)
                }
                HStack {
                    Text("Trial remaining")
                    Spacer()
                    Text("\(licenseManager.trialRemaining)")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Trial") {
                Button("Reset Trial") {
                    licenseManager.debugResetTrial()
                }
                Button("Exhaust Trial") {
                    licenseManager.debugExhaustTrial()
                }
            }

            Section("License") {
                Button("Force Licensed") {
                    licenseManager.debugActivate()
                }
                .disabled(licenseManager.isLicensed)
                Button("Deactivate") {
                    licenseManager.deactivate()
                }
                .foregroundStyle(.red)
                .disabled(!licenseManager.isLicensed)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .padding()
    }
}
#endif
