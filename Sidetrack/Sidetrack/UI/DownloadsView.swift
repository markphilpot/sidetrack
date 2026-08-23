import SwiftUI

struct DownloadsView: View {
    @State private var manager = DownloadManager.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            itemList
            Divider()
            footer
        }
        .frame(minWidth: 380, idealWidth: 420, minHeight: 300, idealHeight: 420, maxHeight: .infinity)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("Downloads")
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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                .frame(maxHeight: .infinity)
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

            // Sidetrack has no Dock icon and no menu bar item — this is the only way out.
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
                    .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
