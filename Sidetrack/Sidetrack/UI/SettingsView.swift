import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @State private var settings = AppSettings.shared
    @State private var licenseManager = LicenseManager.shared
    @State private var showingLicenseSheet = false
    @State private var showFolderError = false
    @State private var folderErrorMessage = ""

    private var licenseSection: some View {
        Section("License") {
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
        .sheet(isPresented: $showingLicenseSheet) {
            LicenseSheet()
        }
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text(settings.resolvedDownloadFolder().path(percentEncoded: false))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Choose…") {
                        chooseFolder()
                    }
                }
            } header: {
                Text("Download Folder")
            }

            Section {
                Toggle("Start Sidetrack at Login", isOn: Binding(
                    get: { settings.startOnLogin },
                    set: { newValue in
                        setLoginItem(enabled: newValue)
                    }
                ))
                Toggle("Enable Notifications", isOn: Binding(
                    get: { settings.notificationsEnabled },
                    set: { settings.notificationsEnabled = $0 }
                ))
            }

            licenseSection
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .padding()
        .alert("Could not set folder", isPresented: $showFolderError) {
            Button("OK") {}
        } message: {
            Text(folderErrorMessage)
        }
    }

    // MARK: - Folder picker

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        panel.message = "Choose a folder for downloaded files"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        AppSettings.shared.stopAccessingDownloadFolder()

        guard url.startAccessingSecurityScopedResource() else {
            showFolderError = true
            folderErrorMessage = "Permission denied for the selected folder."
            return
        }

        settings.downloadFolder = url
    }

    // MARK: - Login item

    private func setLoginItem(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            settings.startOnLogin = enabled
        } catch {
            showFolderError = true
            folderErrorMessage = "Could not \(enabled ? "enable" : "disable") login item: \(error.localizedDescription)"
        }
    }
}
