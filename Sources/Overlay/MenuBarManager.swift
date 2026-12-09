import AppKit

final class MenuBarManager {
    private var statusItem: NSStatusItem!
    private var captureItem: NSMenuItem!
    private var setLiveAreaItem: NSMenuItem!
    private var modeMenu: NSMenu!
    private var providerMenu: NSMenu!
    private var keyMenu: NSMenu!
    private var modelMenu: NSMenu!
    var onCapture: (() -> Void)?
    var onSetLiveArea: (() -> Void)?
    var onSelectMode: ((CaptureMode) -> Void)?
    var onSelectProvider: ((String) -> Void)?
    var onSelectKey: ((String) -> Void)?
    var onSelectModel: ((String) -> Void)?

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "eye.circle", accessibilityDescription: "Overlay")
        }

        let menu = NSMenu()

        captureItem = NSMenuItem(title: "Capture  ⌘⇧", action: #selector(triggerCapture), keyEquivalent: "")
        captureItem.target = self
        menu.addItem(captureItem)

        setLiveAreaItem = NSMenuItem(title: "Set Live Area…", action: #selector(triggerSetLiveArea), keyEquivalent: "")
        setLiveAreaItem.target = self
        setLiveAreaItem.isHidden = true
        menu.addItem(setLiveAreaItem)
        menu.addItem(.separator())

        let modeItem = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
        modeMenu = NSMenu()
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)
        menu.addItem(.separator())

        let providerItem = NSMenuItem(title: "Provider", action: nil, keyEquivalent: "")
        providerMenu = NSMenu()
        providerItem.submenu = providerMenu
        menu.addItem(providerItem)

        let keyItem = NSMenuItem(title: "API Key", action: nil, keyEquivalent: "")
        keyMenu = NSMenu()
        keyItem.submenu = keyMenu
        menu.addItem(keyItem)

        let modelItem = NSMenuItem(title: "Model", action: nil, keyEquivalent: "")
        modelMenu = NSMenu()
        modelItem.submenu = modelMenu
        menu.addItem(modelItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    func setCaptureMode(_ mode: CaptureMode) {
        modeMenu.removeAllItems()
        for candidate in CaptureMode.allCases {
            let item = NSMenuItem(title: candidate.rawValue, action: #selector(selectMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = candidate.rawValue
            item.state = candidate == mode ? .on : .off
            modeMenu.addItem(item)
        }

        captureItem.title = mode == .screenshot
            ? "Capture  ⌘⇧"
            : "Analyze Live Area  ⌘⇧"
        setLiveAreaItem.isHidden = mode != .liveArea
    }

    /// Populate the API Key submenu. `names` are env var names, `active` gets a checkmark.
    func setAPIKeys(names: [String], active: String) {
        keyMenu.removeAllItems()
        if names.isEmpty {
            let item = NSMenuItem(title: "No keys in .env", action: nil, keyEquivalent: "")
            item.isEnabled = false
            keyMenu.addItem(item)
            return
        }
        for name in names {
            let item = NSMenuItem(title: name, action: #selector(selectKey(_:)), keyEquivalent: "")
            item.target = self
            item.state = name == active ? .on : .off
            keyMenu.addItem(item)
        }
    }

    func setProviders(names: [String], active: String) {
        providerMenu.removeAllItems()
        for name in names {
            let item = NSMenuItem(title: name, action: #selector(selectProvider(_:)), keyEquivalent: "")
            item.target = self
            item.state = name == active ? .on : .off
            providerMenu.addItem(item)
        }
    }

    @objc private func selectProvider(_ sender: NSMenuItem) {
        onSelectProvider?(sender.title)
    }

    func setModels(names: [String], active: String) {
        modelMenu.removeAllItems()
        for name in names {
            let item = NSMenuItem(title: name, action: #selector(selectModel(_:)), keyEquivalent: "")
            item.target = self
            item.state = name == active ? .on : .off
            modelMenu.addItem(item)
        }
    }

    @objc private func selectKey(_ sender: NSMenuItem) {
        onSelectKey?(sender.title)
    }

    @objc private func selectModel(_ sender: NSMenuItem) {
        onSelectModel?(sender.title)
    }

    @objc private func triggerCapture() {
        onCapture?()
    }

    @objc private func triggerSetLiveArea() {
        onSetLiveArea?()
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let mode = CaptureMode(rawValue: rawValue) else { return }
        onSelectMode?(mode)
    }
}
