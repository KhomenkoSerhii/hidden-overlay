import AppKit
import SwiftUI
import Combine

@MainActor
final class OverlayWindowController {
    let window: OverlayWindow
    /// Small standalone window for the AI answer. Sized to fit the panel, so
    /// everything outside it stays clickable in the underlying apps.
    let panelWindow: OverlayWindow
    let model = OverlayModel()
    let capturer = ScreenCapturer()
    let claude: ClaudeService
    let menuBar: MenuBarManager
    private var cancellables = Set<AnyCancellable>()

    /// Name of the env var currently supplying the API key.
    private var activeKeyName: String

    init() {
        let savedProvider = UserDefaults.standard.string(forKey: "AIProvider")
        let provider = AIProvider.named(savedProvider ?? "") ?? AIProvider.all[0]
        let (keyName, apiKey) = Self.resolveKey(for: provider)
        activeKeyName = keyName
        if apiKey.isEmpty {
            print("⚠️  \(provider.keyPrefix) not set.")
        }
        claude = ClaudeService(provider: provider, model: Self.resolveModel(for: provider), apiKey: apiKey)

        let screen = NSScreen.main ?? NSScreen.screens[0]
        window = OverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.setFrame(screen.frame, display: false)

        panelWindow = OverlayWindow(
            contentRect: CGRect(x: 0, y: 0, width: 520, height: 120),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panelWindow.ignoresMouseEvents = false

        menuBar = MenuBarManager()
        refreshMenus()

        menuBar.onSelectProvider = { [weak self] name in
            guard let self, let provider = AIProvider.named(name) else { return }
            UserDefaults.standard.set(name, forKey: "AIProvider")
            let (keyName, key) = Self.resolveKey(for: provider)
            self.claude.provider = provider
            self.claude.model = Self.resolveModel(for: provider)
            self.claude.apiKey = key
            self.activeKeyName = keyName
            self.refreshMenus()
        }
        menuBar.onSelectKey = { [weak self] name in
            guard let self, let key = ProcessInfo.processInfo.environment[name], !key.isEmpty else { return }
            self.claude.apiKey = key
            self.activeKeyName = name
            UserDefaults.standard.set(name, forKey: "AIKey.\(self.claude.provider.name)")
            self.refreshMenus()
        }
        menuBar.onSelectModel = { [weak self] name in
            guard let self else { return }
            self.claude.model = name
            UserDefaults.standard.set(name, forKey: "AIModel.\(self.claude.provider.name)")
            self.refreshMenus()
        }

        // Escape dismisses, Enter scans the current selection
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Esc
                self.dismiss()
                return nil
            }
            if event.keyCode == 36, self.model.isSelecting { // Return — scan selection, or full screen if none
                Task { @MainActor [weak self] in
                    await self?.captureAndAnalyze()
                }
                return nil
            }
            return event
        }

        // Right-click in selection mode also triggers a scan
        NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            guard let self, self.model.isSelecting, event.window === self.window else { return event }
            Task { @MainActor [weak self] in
                await self?.captureAndAnalyze()
            }
            return nil
        }
    }

    // MARK: - Provider / key / model resolution

    private static func keyNames(for provider: AIProvider) -> [String] {
        let env = ProcessInfo.processInfo.environment
        return env.keys
            .filter { $0.hasPrefix(provider.keyPrefix) && !(env[$0] ?? "").isEmpty }
            .sorted()
    }

    private static func resolveKey(for provider: AIProvider) -> (name: String, key: String) {
        let names = keyNames(for: provider)
        let saved = UserDefaults.standard.string(forKey: "AIKey.\(provider.name)")
        let name = names.contains(saved ?? "") ? saved! : (names.first ?? provider.keyPrefix)
        return (name, ProcessInfo.processInfo.environment[name] ?? "")
    }

    private static func resolveModel(for provider: AIProvider) -> String {
        let saved = UserDefaults.standard.string(forKey: "AIModel.\(provider.name)")
        return provider.models.contains(saved ?? "") ? saved! : provider.models[0]
    }

    private func refreshMenus() {
        let provider = claude.provider
        menuBar.setProviders(names: AIProvider.all.map(\.name), active: provider.name)
        menuBar.setAPIKeys(names: Self.keyNames(for: provider), active: activeKeyName)
        menuBar.setModels(names: provider.models, active: claude.model)
    }

    func setup() {
        let onScan: () -> Void = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.captureAndAnalyze()
            }
        }
        let hostingView = NSHostingView(rootView: OverlayView(model: model, onScan: onScan))
        if #available(macOS 13.0, *) {
            // Don't let SwiftUI shrink the fullscreen window to its content's
            // intrinsic size (zero when selection mode is off)
            hostingView.sizingOptions = []
        }
        let screen = NSScreen.main ?? NSScreen.screens[0]
        hostingView.frame = screen.frame
        window.contentView = hostingView
        window.setFrame(screen.frame, display: true)

        panelWindow.contentView = NSHostingView(rootView: ResultPanelView(model: model))

        // Show/hide the answer panel as model state changes
        model.$isVisible
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in
                if visible { self?.showPanel() } else { self?.panelWindow.orderOut(nil) }
            }
            .store(in: &cancellables)

        // Refit the panel window when its content changes
        model.$answer
            .combineLatest(model.$isLoading)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                guard let self, self.panelWindow.isVisible else { return }
                self.fitPanelToContent()
            }
            .store(in: &cancellables)
    }

    func startSelectionMode() {
        model.startSelection()
        let screen = NSScreen.main ?? NSScreen.screens[0]
        window.setFrame(screen.frame, display: true)
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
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
        window.ignoresMouseEvents = true

        let imageData = await capturer.capture(selectionRect: rect, screenFrame: screenFrame, scaleFactor: scaleFactor)

        // Keep the fullscreen window hidden — only the small panel appears,
        // so clicks outside it reach the underlying apps.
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

    private func showPanel() {
        fitPanelToContent()
        panelWindow.orderFrontRegardless()
    }

    /// Resize the panel window to its SwiftUI content and pin it to the
    /// bottom-right corner of the screen (unless the user moved it).
    private func fitPanelToContent() {
        guard let hosting = panelWindow.contentView else { return }
        hosting.layoutSubtreeIfNeeded()
        var size = hosting.fittingSize
        size.width = 520
        size.height = max(size.height, 60)

        let screen = panelWindow.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let origin: CGPoint
        if panelWindow.isVisible {
            // Keep the top-left corner anchored so the panel grows downward-stable
            origin = CGPoint(x: panelWindow.frame.minX, y: panelWindow.frame.maxY - size.height)
        } else {
            origin = CGPoint(x: vf.maxX - size.width - 20, y: vf.minY + 20)
        }
        panelWindow.setFrame(CGRect(origin: origin, size: size), display: true)
    }

    private func dismiss() {
        model.dismiss()
        window.orderOut(nil)
        window.ignoresMouseEvents = true
        panelWindow.orderOut(nil)
    }
}
