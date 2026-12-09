import AppKit
import SwiftUI
import Combine

@MainActor
final class OverlayWindowController {
    let window: OverlayWindow
    /// User-resizable standalone answer window. Everything outside it stays
    /// clickable in the underlying apps.
    let panelWindow: OverlayWindow
    let model = OverlayModel()
    let capturer = ScreenCapturer()
    let claude: ClaudeService
    let menuBar: MenuBarManager
    private var cancellables = Set<AnyCancellable>()
    private var selectionScreen: NSScreen?
    private var panelTargetScreenFrame: CGRect?
    private var panelTargetSelectionRect: CGRect?
    private var captureMode: CaptureMode = .screenshot
    private var isConfiguringLiveArea = false
    private var liveAreaRect: CGRect?
    private var liveAreaScreenFrame: CGRect?

    private static let defaultPanelSize = CGSize(width: 520, height: 220)
    private static let minimumPanelSize = CGSize(width: 360, height: 120)
    private static let maximumPanelSize = CGSize(width: 1100, height: 900)
    private static let panelWidthKey = "AnswerPanelWidth"
    private static let panelHeightKey = "AnswerPanelHeight"

    /// Name of the env var currently supplying the API key.
    private var activeKeyName: String

    init() {
        captureMode = CaptureMode(
            rawValue: UserDefaults.standard.string(forKey: "CaptureMode") ?? ""
        ) ?? .screenshot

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
        // The fullscreen selection surface must consume drag gestures itself;
        // otherwise AppKit moves the entire gray overlay window.
        window.isMovable = false
        window.isMovableByWindowBackground = false
        window.setFrame(screen.frame, display: false)

        panelWindow = OverlayWindow(
            contentRect: CGRect(origin: .zero, size: Self.savedPanelSize()),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        panelWindow.isMovable = true
        panelWindow.isMovableByWindowBackground = true
        panelWindow.ignoresMouseEvents = false
        panelWindow.minSize = Self.minimumPanelSize
        panelWindow.maxSize = Self.maximumPanelSize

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
        menuBar.onSelectMode = { [weak self] mode in
            guard let self else { return }
            self.captureMode = mode
            UserDefaults.standard.set(mode.rawValue, forKey: "CaptureMode")
            self.refreshMenus()
            if mode == .liveArea && self.liveAreaRect == nil {
                self.startSelectionMode(configuringLiveArea: true)
            }
        }
        menuBar.onSetLiveArea = { [weak self] in
            self?.startSelectionMode(configuringLiveArea: true)
        }

        // Escape dismisses, Enter scans the current selection
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Esc
                self.dismiss()
                return nil
            }
            if event.keyCode == 36, self.model.isSelecting { // Return — scan selection, or full screen if none
                self.handleSelectionAction()
                return nil
            }
            return event
        }

        // Right-click in selection mode also triggers a scan
        NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            guard let self, self.model.isSelecting, event.window === self.window else { return event }
            self.handleSelectionAction()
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
        menuBar.setCaptureMode(captureMode)
        menuBar.setProviders(names: AIProvider.all.map(\.name), active: provider.name)
        menuBar.setAPIKeys(names: Self.keyNames(for: provider), active: activeKeyName)
        menuBar.setModels(names: provider.models, active: claude.model)
    }

    func setup() {
        let onScan: () -> Void = { [weak self] in
            self?.handleSelectionAction()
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

        NotificationCenter.default.publisher(for: NSWindow.didResizeNotification, object: panelWindow)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.persistPanelSize() }
            .store(in: &cancellables)
    }

    func performPrimaryAction() {
        switch captureMode {
        case .screenshot:
            startSelectionMode(configuringLiveArea: false)
        case .liveArea:
            guard let liveAreaRect,
                  let screenFrame = liveAreaScreenFrame,
                  let screen = NSScreen.screens.first(where: { $0.frame == screenFrame }) else {
                startSelectionMode(configuringLiveArea: true)
                return
            }
            Task { @MainActor [weak self] in
                await self?.captureAndAnalyze(selectionRect: liveAreaRect, on: screen)
            }
        }
    }

    private func startSelectionMode(configuringLiveArea: Bool) {
        let screen = Self.screenContainingMouse()
        if selectionScreen?.frame != screen.frame {
            model.lastSelectionRect = .zero
        }
        selectionScreen = screen
        isConfiguringLiveArea = configuringLiveArea
        model.startSelection(actionTitle: configuringLiveArea ? "Set Live Area" : "Scan")
        window.setFrame(screen.frame, display: true)
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
    }

    private func handleSelectionAction() {
        if isConfiguringLiveArea {
            saveLiveArea()
            return
        }

        let rect = model.selectionRect.isEmpty ? nil : model.selectionRect
        let screen = selectionScreen ?? window.screen ?? Self.screenContainingMouse()
        Task { @MainActor [weak self] in
            await self?.captureAndAnalyze(selectionRect: rect, on: screen)
        }
    }

    private func saveLiveArea() {
        let rect = model.selectionRect
        guard !rect.isEmpty else {
            NSSound.beep()
            return
        }

        let screen = selectionScreen ?? window.screen ?? Self.screenContainingMouse()
        liveAreaRect = rect
        liveAreaScreenFrame = screen.frame
        isConfiguringLiveArea = false
        model.dismiss()
        window.orderOut(nil)
        window.ignoresMouseEvents = true
        print("[live] saved area \(Int(rect.width))×\(Int(rect.height)) on screen \(screen.frame)")
    }

    private func captureAndAnalyze(selectionRect rect: CGRect?, on screen: NSScreen) async {
        model.isSelecting = false
        model.isLoading = true
        model.answer = ""

        // sharingType = .none causes the compositor to render the window as an opaque
        // black rectangle in CGWindowListCreateImage even when alphaValue = 0.
        // Ordering the window out removes it from the compositor stack entirely.
        let screenFrame = screen.frame
        let scaleFactor = screen.backingScaleFactor
        panelTargetScreenFrame = screenFrame
        panelTargetSelectionRect = rect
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
            let answer = try await analyzeWithProviderFallback(imageData: imageData)
            model.answer = answer
        } catch {
            model.answer = "Error: \(error.localizedDescription)"
        }

        model.isLoading = false
    }

    /// First let the selected provider try its alternate model. If that still
    /// fails for any reason, switch once to the next provider with a configured
    /// key and retry. Limiting the provider switch to one prevents retry loops.
    private func analyzeWithProviderFallback(imageData: Data) async throws -> String {
        let originalProvider = claude.provider.name

        do {
            let answer = try await claude.analyze(imageData: imageData)
            persistActiveModel()
            return answer
        } catch {
            guard activateProviderFallback(after: originalProvider, error: error) else {
                throw error
            }

            let answer = try await claude.analyze(imageData: imageData)
            persistActiveModel()
            return answer
        }
    }

    /// Move to the next configured provider in menu order and persist it so
    /// future captures do not immediately repeat the request that just failed.
    private func activateProviderFallback(after originalProvider: String, error: Error) -> Bool {
        guard claude.provider.name == originalProvider,
              let originalIndex = AIProvider.all.firstIndex(where: { $0.name == originalProvider }) else {
            return false
        }

        for offset in 1..<AIProvider.all.count {
            let candidate = AIProvider.all[(originalIndex + offset) % AIProvider.all.count]
            let (keyName, key) = Self.resolveKey(for: candidate)
            guard !key.isEmpty else { continue }

            claude.provider = candidate
            claude.model = Self.resolveModel(for: candidate)
            claude.apiKey = key
            activeKeyName = keyName
            UserDefaults.standard.set(candidate.name, forKey: "AIProvider")
            refreshMenus()

            print("[ai] \(originalProvider) failed (\(error.localizedDescription)); switched to \(candidate.name) (\(claude.model))")
            return true
        }

        print("[ai] \(originalProvider) failed and no other configured provider is available")
        return false
    }

    private func persistActiveModel() {
        UserDefaults.standard.set(claude.model, forKey: "AIModel.\(claude.provider.name)")
        refreshMenus()
    }

    private func showPanel() {
        positionPanelForLastCapture()
        panelWindow.orderFrontRegardless()
    }

    /// Put the answer on the display where the capture happened. Prefer just
    /// below the selected region; if there is no room, place it above instead.
    /// Full-screen captures fall back to the display's top-right.
    private func positionPanelForLastCapture() {
        let screen = panelTargetScreenFrame.flatMap { targetFrame in
            NSScreen.screens.first(where: { $0.frame == targetFrame })
        } ?? selectionScreen ?? Self.screenContainingMouse()
        let vf = screen.visibleFrame
        let size = CGSize(
            width: min(panelWindow.frame.width, max(Self.minimumPanelSize.width, vf.width - 40)),
            height: min(panelWindow.frame.height, max(Self.minimumPanelSize.height, vf.height - 40))
        )

        let proposedOrigin: CGPoint
        if let selection = panelTargetSelectionRect, !selection.isEmpty {
            let gap: CGFloat = 12
            let selectionLeft = screen.frame.minX + selection.minX
            let selectionTop = screen.frame.maxY - selection.minY
            let selectionBottom = screen.frame.maxY - selection.maxY
            let belowY = selectionBottom - gap - size.height
            let aboveY = selectionTop + gap

            proposedOrigin = CGPoint(
                x: selectionLeft,
                y: belowY >= vf.minY ? belowY : aboveY
            )
        } else {
            proposedOrigin = CGPoint(x: vf.maxX - size.width - 20, y: vf.maxY - size.height - 20)
        }

        let origin = CGPoint(
            x: min(max(proposedOrigin.x, vf.minX), vf.maxX - size.width),
            y: min(max(proposedOrigin.y, vf.minY), vf.maxY - size.height)
        )
        panelWindow.setFrame(CGRect(origin: origin, size: size), display: true)
    }

    private static func screenContainingMouse() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: {
            NSMouseInRect(mouseLocation, $0.frame, false)
        }) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private static func savedPanelSize() -> CGSize {
        let defaults = UserDefaults.standard
        let storedWidth = defaults.double(forKey: panelWidthKey)
        let storedHeight = defaults.double(forKey: panelHeightKey)
        let width = storedWidth > 0 ? storedWidth : defaultPanelSize.width
        let height = storedHeight > 0 ? storedHeight : defaultPanelSize.height
        return CGSize(
            width: min(max(width, minimumPanelSize.width), maximumPanelSize.width),
            height: min(max(height, minimumPanelSize.height), maximumPanelSize.height)
        )
    }

    private func persistPanelSize() {
        let size = panelWindow.frame.size
        UserDefaults.standard.set(size.width, forKey: Self.panelWidthKey)
        UserDefaults.standard.set(size.height, forKey: Self.panelHeightKey)
    }

    private func dismiss() {
        model.dismiss()
        window.orderOut(nil)
        window.ignoresMouseEvents = true
        panelWindow.orderOut(nil)
    }
}
