import AppKit
import SwiftUI

final class StatusBarController {
    private var statusItem: NSStatusItem
    private var popover: NSPopover
    private var eventMonitor: Any?
    private var animationTimer: Timer?

    private static let idleIconName = "MenuBarIcon"
    private static let menuBarIconSize = NSSize(width: 20, height: 20)
    private var pulseState = false

    init() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 300, height: 400)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: DownloadsView())

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = Self.loadMenuBarIcon()
            button.image?.isTemplate = true
            button.action = #selector(togglePopover)
            button.target = self
        }

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            if self?.popover.isShown == true {
                self?.closePopover()
            }
        }

        observeDownloadActivity()
    }

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        animationTimer?.invalidate()
    }

    // MARK: - Popover toggle

    @objc private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    // MARK: - Icon animation

    private func observeDownloadActivity() {
        animationTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateIcon()
        }
    }

    private func updateIcon() {
        let active = DownloadManager.shared.activeCount
        guard let button = statusItem.button else { return }

        let baseImage = Self.loadMenuBarIcon()

        if active > 0 {
            pulseState.toggle()
            let composed = badgedImage(base: baseImage, count: active, dimmed: pulseState)
            button.image = composed
            button.image?.isTemplate = false
        } else {
            button.image = baseImage
            button.image?.isTemplate = true
        }
    }

    private static func loadMenuBarIcon() -> NSImage {
        let image = NSImage(named: idleIconName)
            ?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Sidetrack")!
        image.size = menuBarIconSize
        return image
    }

    private func badgedImage(base: NSImage, count: Int, dimmed: Bool) -> NSImage {
        let size = NSSize(width: 22, height: 22)
        let image = NSImage(size: size)
        image.lockFocus()

        // Fill with the appropriate tint color, then use the icon as an alpha mask
        // so the result matches the menu bar appearance (white in dark, black in light).
        let appearance = statusItem.button?.effectiveAppearance ?? NSApp.effectiveAppearance
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tint = (isDark ? NSColor.white : NSColor.black).withAlphaComponent(dimmed ? 0.5 : 1.0)
        tint.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()

        let icon = base.copy() as! NSImage
        icon.isTemplate = false
        icon.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .destinationIn, fraction: 1.0)

        let badgeSize: CGFloat = 10
        let badgeOrigin = NSPoint(x: size.width - badgeSize, y: size.height - badgeSize)
        let badgeRect = NSRect(origin: badgeOrigin, size: NSSize(width: badgeSize, height: badgeSize))

        NSColor.systemRed.setFill()
        let badgePath = NSBezierPath(ovalIn: badgeRect)
        badgePath.fill()

        if count < 10 {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 7),
                .foregroundColor: NSColor.white
            ]
            let str = "\(count)" as NSString
            let strSize = str.size(withAttributes: attrs)
            let strOrigin = NSPoint(
                x: badgeOrigin.x + (badgeSize - strSize.width) / 2,
                y: badgeOrigin.y + (badgeSize - strSize.height) / 2
            )
            str.draw(at: strOrigin, withAttributes: attrs)
        }

        image.unlockFocus()
        return image
    }
}
