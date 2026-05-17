import SwiftUI
import ServiceManagement

struct GeneralSettingsView: View {
    @State private var settings = AppSettings.shared
    @State private var showFolderError = false
    @State private var folderErrorMessage = ""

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
