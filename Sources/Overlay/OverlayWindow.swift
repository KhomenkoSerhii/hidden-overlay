import AppKit

final class OverlayWindow: NSPanel {
    override init(
        contentRect: NSRect,
        styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        // Core: excluded from all screen capture / sharing APIs
        sharingType = .none

        // Float above everything including full-screen apps
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovableByWindowBackground = true
        ignoresMouseEvents = true  // set false only when panel is visible
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    // Allow key events even without being key window
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
