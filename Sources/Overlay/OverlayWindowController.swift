import AppKit
import SwiftUI

@MainActor
final class OverlayWindowController {
    let window: OverlayWindow
    let model = OverlayModel()
    let capturer = ScreenCapturer()
    let claude: ClaudeService
    let menuBar: MenuBarManager

    init() {
        let apiKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? ""
        if apiKey.isEmpty {
            print("⚠️  ANTHROPIC_API_KEY not set.")
        }
        claude = ClaudeService(apiKey: apiKey)

        let screen = NSScreen.main ?? NSScreen.screens[0]
        window = OverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.setFrame(screen.frame, display: false)

        menuBar = MenuBarManager()

        // Dismiss on Escape
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.dismiss() }
            return event
        }
    }

    func setup() {
        let onScan: () -> Void = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.captureAndAnalyze()
            }
        }
        let hostingView = NSHostingView(rootView: OverlayView(model: model, onScan: onScan))
        let screen = NSScreen.main ?? NSScreen.screens[0]
        hostingView.frame = screen.frame
        window.contentView = hostingView
        window.orderFrontRegardless()
    }

    func startSelectionMode() {
        model.startSelection()
        window.ignoresMouseEvents = false
    }

    func captureAndAnalyze() async {
        let rect = model.selectionRect.isEmpty ? nil : model.selectionRect
        model.isSelecting = false
        model.isLoading = true
        model.answer = ""

        // sharingType = .none causes the compositor to render the window as an opaque
        // black rectangle in CGWindowListCreateImage even when alphaValue = 0.
        // Ordering the window out removes it from the compositor stack entirely.
        let screen = window.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let screenFrame = screen.frame
        let scaleFactor = screen.backingScaleFactor
        window.orderOut(nil)

        let imageData = await capturer.capture(selectionRect: rect, screenFrame: screenFrame, scaleFactor: scaleFactor)

        window.orderFrontRegardless()
        window.ignoresMouseEvents = false
        model.show()

        guard let imageData else {
            model.answer = "Failed to capture screen."
            model.isLoading = false
            return
        }

        do {
            let answer = try await claude.analyze(imageData: imageData)
            model.answer = answer
        } catch {
            model.answer = "Error: \(error.localizedDescription)"
        }

        model.isLoading = false
    }

    private func dismiss() {
        model.dismiss()
        window.ignoresMouseEvents = true
    }
}
