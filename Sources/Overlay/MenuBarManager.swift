import AppKit

final class MenuBarManager {
    private var statusItem: NSStatusItem!
    var onCapture: (() -> Void)?

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "eye.circle", accessibilityDescription: "Overlay")
        }

        let menu = NSMenu()

        let captureItem = NSMenuItem(title: "Capture  ⌘⇧Space", action: #selector(triggerCapture), keyEquivalent: "")
        captureItem.target = self
        menu.addItem(captureItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @objc private func triggerCapture() {
        onCapture?()
    }
}
