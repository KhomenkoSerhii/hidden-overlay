import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: OverlayWindowController!
    var hotkeyManager = HotkeyManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = OverlayWindowController()
        controller.setup()

        let trigger: () -> Void = {
            Task { @MainActor in
                self.controller.performPrimaryAction()
            }
        }

        hotkeyManager.register(handler: trigger)
        controller.menuBar.onCapture = trigger
    }
}
