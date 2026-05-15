import SwiftUI

struct DownloadRowView: View {
    let item: DownloadItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.filename)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                statusIcon
            }

            switch item.status {
            case .queued:
                Text("Queued")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)

            case .downloading:
                VStack(alignment: .leading, spacing: 2) {
                    ProgressView(value: item.progress)
                        .progressViewStyle(.linear)
                    HStack {
                        Text(bytesLabel)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let eta = estimatedTimeLabel {
                            Text(eta)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

            case .done:
                HStack {
                    Text(completedSizeLabel)
                    Text("·")
                    TimelineView(.everyMinute) { _ in
                        Text(dateTimeLabel)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            case .failed:
                Text(item.errorMessage ?? "Download failed")
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if item.status == .done, let localURL = item.localURL {
                NSWorkspace.shared.activateFileViewerSelecting([localURL])
            }
        }
    }

    // MARK: - Subviews

    private var statusIcon: some View {
        Group {
            switch item.status {
            case .queued:
                Image(systemName: "clock")
                    .foregroundStyle(.secondary)
            case .downloading:
                ProgressView()
                    .scaleEffect(0.6)
                    .frame(width: 14, height: 14)
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
            }
        }
        .font(.system(size: 12))
    }

    // MARK: - Labels

    private var bytesLabel: String {
        let received = ByteCountFormatter.string(fromByteCount: item.bytesReceived, countStyle: .file)
        if let total = item.totalBytes {
            let t = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
            return "\(received) / \(t)"
        }
        return received
    }

    private var completedSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: item.bytesReceived, countStyle: .file)
    }

    private var estimatedTimeLabel: String? {
        nil
    }
    
    private var dateTimeLabel: String {
        guard let completed = item.completedAt else { return "" }
        let now = Date()
        if now.timeIntervalSince(completed) > 12 * 3600 {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            return formatter.string(from: completed)
        }
        
        return timeAgoLabel
    }

    private var timeAgoLabel: String {
        guard let completed = item.completedAt else { return "" }
        let now = Date()
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        // Clamp to now so a just-completed item never appears as a future date
        return formatter.localizedString(for: min(completed, now), relativeTo: now)
    }
}
