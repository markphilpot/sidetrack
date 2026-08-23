import SwiftUI

struct PopoverView: View {
    @State private var manager = DownloadManager.shared
    @State private var settings = AppSettings.shared
    @State private var showingLicense = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            itemList
            Divider()
            footer
        }
        .frame(width: 300)
        .sheet(isPresented: $showingLicense) { LicenseSheet() }
        .onReceive(NotificationCenter.default.publisher(for: .showPaywall)) { _ in showingLicense = true }
        .onReceive(NotificationCenter.default.publisher(for: .quitApp)) { _ in NSApp.terminate(nil) }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("Sidetrack")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            if manager.activeCount > 0 {
                Text("\(manager.activeCount)")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Item List

    private var itemList: some View {
        Group {
            if manager.items.isEmpty {
                Text("No downloads yet")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(sortedItems) { item in
                            DownloadRowView(item: item)
                                .padding(.horizontal, 12)
                            if item.id != sortedItems.last?.id {
                                Divider().padding(.leading, 12)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 320)
            }
        }
    }

    private var sortedItems: [DownloadItem] {
        let active = manager.items.filter { $0.status == .queued || $0.status == .downloading }
        let finished = manager.items.filter { $0.status == .done || $0.status == .failed }
            .sorted { ($0.completedAt ?? $0.startedAt) > ($1.completedAt ?? $1.startedAt) }
        return active + finished
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Open Folder") {
                NSWorkspace.shared.open(AppSettings.shared.resolvedDownloadFolder())
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))

            Spacer()

            Button("Clear") {
                manager.clearHistory()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .disabled(manager.items.filter { $0.status == .done || $0.status == .failed }.isEmpty)

            Button {
                SettingsWindowController.shared.showWindow(nil)
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Image(systemName: "gear")
            }
            .buttonStyle(.plain)
            .font(.system(size: 13))

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .bold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
