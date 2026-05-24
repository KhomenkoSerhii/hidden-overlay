import AppKit
import Carbon

final class HotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    // Static because the Carbon callback is a C function pointer with no closure capture
    private static var handler: (() -> Void)?

    // Default: Cmd + Shift + Space
    func register(
        keyCode: UInt32 = UInt32(kVK_Space),
        modifiers: UInt32 = UInt32(cmdKey | shiftKey),
        handler: @escaping () -> Void
    ) {
        HotkeyManager.handler = handler

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ -> OSStatus in
                HotkeyManager.handler?()
                return noErr
            },
            1,
            &eventSpec,
            nil,
            nil
        )

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = fourCharCode("OVL1")
        hotKeyID.id = 1

        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    deinit {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref) }
    }
}

private func fourCharCode(_ s: String) -> FourCharCode {
    s.utf8.prefix(4).reduce(0) { ($0 << 8) | FourCharCode($1) }
}
