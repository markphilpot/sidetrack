import XCTest
import AppKit
import SwiftUI
@testable import Sidetrack

/// Regression coverage for DownloadsView's declared ideal size.
///
/// MainWindowController sizes the window once from `DownloadsView.idealSize`
/// and hosts tabs WITHOUT `.preferredContentSize`, so tab switches no longer
/// resize the window. This test guards the layout contract behind that number:
/// asked for its ideal size under an UNSPECIFIED layout proposal, DownloadsView
/// must report a bounded height rather than its full content extent. A
/// ScrollView under an unspecified proposal will report everything it contains,
/// so without the explicit `idealHeight` a long history measured ~2296pt against
/// ~300pt empty — the bug this test was written for.
///
/// If this starts failing, DownloadsView's frame contract broke, and any code
/// that sizes from the view (rather than from the constant) would balloon.
@MainActor
final class DownloadsTabSizingTests: XCTestCase {

    /// Measures what the view reports as its ideal size, which is what
    /// `DownloadsView.idealSize` is meant to describe.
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

        // The view must stay within a sane, screen-friendly bound even with a
        // full 50-item history, and must not balloon roughly linearly with item
        // count the way an unbounded ScrollView would. DownloadsView declares
        // idealHeight alongside minHeight and maxHeight: .infinity, so its
        // reported ideal should track DownloadsView.idealSize.height regardless
        // of item count.
        XCTAssertLessThan(fullHeight, 700, "Downloads ideal height ballooned with a full history: \(fullHeight)pt")
        XCTAssertLessThan(fullHeight - emptyHeight, 50, "Downloads ideal height grew by \(fullHeight - emptyHeight)pt between empty and 50-item history — expected it to stay pinned near the declared idealHeight")
        XCTAssertEqual(fullHeight, DownloadsView.idealSize.height, accuracy: 1,
                       "Downloads no longer reports the ideal height MainWindowController sizes the window from")
    }

    /// Switching tabs must not resize the window. This regressed once already:
    /// hosting each tab with `.preferredContentSize` let every tab report its own
    /// ideal size, and NSTabViewController resized the window to match on each
    /// switch — so moving between Downloads and General visibly jumped the window.
    ///
    /// This asserts the MECHANISM, not the resize itself: driving a real tab
    /// switch and watching window.frame does not reproduce the resize in a test
    /// host (verified — such a test passes against the buggy code too, which is
    /// worse than no test). A hosting controller only publishes a non-zero
    /// preferredContentSize when it is asked to size itself from its content,
    /// and that published value is the only thing NSTabViewController can resize
    /// the window to. No tab publishing one means no tab can move the window.
    func test_noTabPublishesAPreferredContentSize() {
        // MainWindowController shares the app's real UserDefaults domain, and
        // constructing its window touches the saved-frame key. Save and restore
        // it so running tests cannot move the user's actual window.
        let frameKey = "NSWindow Frame MainWindow"
        let savedFrame = UserDefaults.standard.string(forKey: frameKey)
        defer {
            if let savedFrame {
                UserDefaults.standard.set(savedFrame, forKey: frameKey)
            } else {
                UserDefaults.standard.removeObject(forKey: frameKey)
            }
        }

        guard let window = MainWindowController.shared.window,
              let tabViewController = window.contentViewController as? NSTabViewController
        else {
            return XCTFail("MainWindowController's window should host an NSTabViewController")
        }
        XCTAssertGreaterThan(tabViewController.tabViewItems.count, 1,
                             "Need at least two tabs to test switching between them")

        for item in tabViewController.tabViewItems {
            guard let hosting = item.viewController else {
                return XCTFail("Tab \(item.label) has no view controller")
            }
            // Force the view to load and lay out; a hosting controller populates
            // preferredContentSize during layout, not at construction.
            hosting.view.layoutSubtreeIfNeeded()

            XCTAssertEqual(hosting.preferredContentSize, .zero,
                           "The \(item.label) tab publishes preferredContentSize \(hosting.preferredContentSize), which lets NSTabViewController resize the window on tab switch. The window sizes itself from DownloadsView.idealSize instead — see MainWindowController.tab(title:symbol:view:).")
        }

        // The window's own size still comes from Downloads, and its minimum must
        // leave room for the widest tab's content.
        XCTAssertEqual(window.contentMinSize.height, DownloadsView.minSize.height, accuracy: 1)
        XCTAssertGreaterThanOrEqual(window.contentMinSize.width, DownloadsView.minSize.width)
    }
}
