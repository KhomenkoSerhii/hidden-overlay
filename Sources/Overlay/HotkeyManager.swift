import AppKit

final class HotkeyManager {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var isHotkeyPressed = false
    private var handler: (() -> Void)?

    // Modifier-only shortcut: Cmd + Shift.
    func register(handler: @escaping () -> Void) {
        self.handler = handler

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleModifierChange(event.modifierFlags)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleModifierChange(event.modifierFlags)
            return event
        }
    }

    deinit {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    private func handleModifierChange(_ flags: NSEvent.ModifierFlags) {
        let relevantFlags = flags.intersection([.command, .shift, .control, .option])
        let hotkeyPressed = relevantFlags.contains([.command, .shift])
            && !relevantFlags.contains(.control)
            && !relevantFlags.contains(.option)

        if hotkeyPressed && !isHotkeyPressed {
            isHotkeyPressed = true
            handler?()
        } else if !hotkeyPressed {
            isHotkeyPressed = false
        }
    }
}
