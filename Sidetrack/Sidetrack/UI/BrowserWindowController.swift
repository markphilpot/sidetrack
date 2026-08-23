import AppKit
import WebKit

final class BrowserWindowController: NSWindowController, WKNavigationDelegate {
    private var webView: WKWebView!
    private var toolbar: NSToolbar!
    private var urlLabel: NSTextField!
    private var isLoading = false

    // Opens a URL in a new browser window. Each call creates a new independent window.
    static func open(_ url: URL) {
        let controller = BrowserWindowController(url: url)
        if let window = controller.window {
            // Register before showing: the window must appear with a menu bar already up.
            WindowPresenceCoordinator.shared.register(window)
        }
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private convenience init(url: URL) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1024, height: 768),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = url.host ?? "Sidetrack Browser"
        window.center()
        self.init(window: window)
        setupWebView()
        setupToolbar()
        load(url)
    }

    // MARK: - Setup

    private func setupWebView() {
        webView = WKWebView(frame: .zero)
        webView.navigationDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false
        window?.contentView?.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: window!.contentView!.topAnchor),
            webView.leadingAnchor.constraint(equalTo: window!.contentView!.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: window!.contentView!.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: window!.contentView!.bottomAnchor)
        ])
    }

    private func setupToolbar() {
        toolbar = NSToolbar(identifier: "BrowserToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window?.toolbar = toolbar
        window?.toolbarStyle = .unified
    }

    private func load(_ url: URL) {
        webView.load(URLRequest(url: url))
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        updateURLBar(webView.url)
        updateReloadStopButton()
        updateNavButtons()
        window?.title = webView.url?.host ?? "Sidetrack Browser"
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        updateURLBar(webView.url)
        updateReloadStopButton()
        updateNavButtons()
        window?.title = webView.title ?? webView.url?.host ?? "Sidetrack Browser"
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        updateReloadStopButton()
    }

    // MARK: - Toolbar actions

    @objc private func goBack() { webView.goBack() }
    @objc private func goForward() { webView.goForward() }
    @objc private func reloadOrStop() {
        if isLoading { webView.stopLoading() } else { webView.reload() }
    }

    // MARK: - Toolbar item updates

    private func updateNavButtons() {
        (toolbar.items.first { $0.itemIdentifier == .back } as? NSToolbarItem)?.isEnabled = webView.canGoBack
        (toolbar.items.first { $0.itemIdentifier == .forward } as? NSToolbarItem)?.isEnabled = webView.canGoForward
    }

    private func updateReloadStopButton() {
        let item = toolbar.items.first { $0.itemIdentifier == .reloadStop }
        let imageName = isLoading ? "xmark" : "arrow.clockwise"
        (item?.view as? NSButton)?.image = NSImage(systemSymbolName: imageName, accessibilityDescription: nil)
    }

    private func updateURLBar(_ url: URL?) {
        urlLabel?.stringValue = url?.absoluteString ?? ""
    }
}

// MARK: - NSToolbarDelegate

extension BrowserWindowController: NSToolbarDelegate {
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch itemIdentifier {
        case .back:
            let item = NSToolbarItem(itemIdentifier: .back)
            let button = NSButton(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")!, target: self, action: #selector(goBack))
            button.bezelStyle = .texturedRounded
            item.view = button
            item.isEnabled = false
            return item
        case .forward:
            let item = NSToolbarItem(itemIdentifier: .forward)
            let button = NSButton(image: NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Forward")!, target: self, action: #selector(goForward))
            button.bezelStyle = .texturedRounded
            item.view = button
            item.isEnabled = false
            return item
        case .reloadStop:
            let item = NSToolbarItem(itemIdentifier: .reloadStop)
            let button = NSButton(image: NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Reload")!, target: self, action: #selector(reloadOrStop))
            button.bezelStyle = .texturedRounded
            item.view = button
            return item
        case .urlBar:
            let item = NSToolbarItem(itemIdentifier: .urlBar)
            let label = NSTextField(labelWithString: "")
            label.isEditable = false
            label.isSelectable = true
            label.lineBreakMode = .byTruncatingMiddle
            label.font = NSFont.systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
            label.frame = NSRect(x: 0, y: 0, width: 400, height: 22)
            urlLabel = label
            item.view = label
            item.minSize = NSSize(width: 200, height: 22)
            item.maxSize = NSSize(width: 800, height: 22)
            return item
        default:
            return nil
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.back, .forward, .reloadStop, .flexibleSpace, .urlBar, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.back, .forward, .reloadStop, .urlBar, .flexibleSpace]
    }
}

// MARK: - Toolbar item identifiers

extension NSToolbarItem.Identifier {
    static let back = NSToolbarItem.Identifier("back")
    static let forward = NSToolbarItem.Identifier("forward")
    static let reloadStop = NSToolbarItem.Identifier("reloadStop")
    static let urlBar = NSToolbarItem.Identifier("urlBar")
}
