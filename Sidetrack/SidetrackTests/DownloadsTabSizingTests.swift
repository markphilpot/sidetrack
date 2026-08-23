import XCTest
import AppKit
import SwiftUI
@testable import Sidetrack

/// Regression coverage for the Downloads tab's preferred content size.
///
/// MainWindowController.Self.tab() hosts each tab view with
/// `hosting.sizingOptions = .preferredContentSize`, which asks the SwiftUI
/// view for its ideal size under an UNSPECIFIED layout proposal. A ScrollView
/// under an unspecified proposal tends to report its full content extent as
/// its ideal size, so a long download history could in principle balloon the
/// tab's preferred height (and therefore the window height) well past a
/// reasonable bound. This test measures that directly rather than guessing.
@MainActor
final class DownloadsTabSizingTests: XCTestCase {

    /// Same construction MainWindowController.Self.tab() performs for the
    /// Downloads tab.
    private func measurePreferredHeight() -> CGFloat {
        let hosting = NSHostingController(rootView: DownloadsView())
        hosting.sizingOptions = .preferredContentSize
        // Force layout so preferredContentSize reflects the current view state.
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.preferredContentSize.height
    }

    func test_downloadsTab_preferredHeightStaysBoundedWithLongHistory() {
        // Save DownloadManager.shared.items so this test does not leak state
        // into other tests. DownloadManager.shared is a singleton that never
        // deallocates, so touching it directly is safe as long as we restore it.
        let originalItems = DownloadManager.shared.items
        defer { DownloadManager.shared.items = originalItems }

        // (a) Empty history.
        DownloadManager.shared.items = []
        let emptyHeight = measurePreferredHeight()

        // (b) 50 completed items — the documented history cap.
        var longHistory: [DownloadItem] = []
        for i in 0..<50 {
            var item = DownloadItem(
                url: URL(string: "https://example.com/file-\(i).zip")!,
                filename: "file-\(i).zip"
            )
            item.status = .done
            item.completedAt = Date()
            longHistory.append(item)
        }
        DownloadManager.shared.items = longHistory
        let fullHeight = measurePreferredHeight()

        // Evidence for the fix decision — printed unconditionally so it shows
        // up in the test log regardless of pass/fail.
        print("[DownloadsTabSizingTests] preferredContentSize.height — empty: \(emptyHeight), 50 items: \(fullHeight)")

        // The Downloads tab must stay within a sane, screen-friendly bound
        // even with a full 50-item history, and must not balloon roughly
        // linearly with item count the way an unbounded ScrollView would.
        // DownloadsView declares idealHeight: 420 alongside minHeight: 300 and
        // maxHeight: .infinity, so NSHostingController.preferredContentSize
        // should track that ideal height regardless of item count.
        XCTAssertLessThan(fullHeight, 700, "Downloads tab preferred height ballooned with a full history: \(fullHeight)pt")
        XCTAssertLessThan(fullHeight - emptyHeight, 50, "Downloads tab preferred height grew by \(fullHeight - emptyHeight)pt between empty and 50-item history — expected it to stay pinned near the declared idealHeight")
    }
}
