import SwiftUI

struct LicenseSettingsView: View {
    @State private var licenseManager = LicenseManager.shared
    @State private var showingLicenseSheet = false

    var body: some View {
        Form {
            Section {
                if licenseManager.isLicensed {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text("Licensed")
                            .foregroundStyle(.green)
                    }
                    if let key = licenseManager.storedKeyObfuscated {
                        HStack {
                            Text("Key")
                            Spacer()
                            Text(key)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Deactivate License") {
                        licenseManager.deactivate()
                    }
                    .foregroundStyle(.red)
                } else {
                    HStack {
                        Text("Trial")
                        Spacer()
                        Text("\(licenseManager.trialRemaining) downloads remaining")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Buy Sidetrack") {
                            NSWorkspace.shared.open(URL(string: "https://sidetrack.timeheart.org/pricing")!)
                        }
                        Spacer()
                        Button("Enter License Key") {
                            showingLicenseSheet = true
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .padding()
        .sheet(isPresented: $showingLicenseSheet) {
            LicenseSheet(directKeyEntry: true)
        }
    }
}
