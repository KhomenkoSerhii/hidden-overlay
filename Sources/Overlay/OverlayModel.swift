import Foundation

enum CaptureMode: String, CaseIterable {
    case screenshot = "Screenshot"
    case liveArea = "Live Area"
}

@MainActor
final class OverlayModel: ObservableObject {
    static let minimumAnswerFontSize: CGFloat = 11
    static let maximumAnswerFontSize: CGFloat = 24
    static let defaultAnswerFontSize: CGFloat = 15
    private static let fontSizeStep: CGFloat = 1

    @Published var answer: String = ""
    @Published var isLoading: Bool = false
    @Published var isVisible: Bool = false
    @Published var isSelecting: Bool = false
    @Published var selectionRect: CGRect = .zero
    @Published var selectionActionTitle: String = "Scan"
    @Published private(set) var answerFontSize: CGFloat
    /// Last committed selection, survives dismiss so the next session can restore it.
    var lastSelectionRect: CGRect = .zero

    init() {
        let defaults = UserDefaults.standard
        let savedSize = defaults.object(forKey: "AnswerFontSize") == nil
            ? Double(Self.defaultAnswerFontSize)
            : defaults.double(forKey: "AnswerFontSize")
        answerFontSize = min(
            max(CGFloat(savedSize), Self.minimumAnswerFontSize),
            Self.maximumAnswerFontSize
        )
    }

    var canDecreaseFontSize: Bool { answerFontSize > Self.minimumAnswerFontSize }
    var canIncreaseFontSize: Bool { answerFontSize < Self.maximumAnswerFontSize }

    func decreaseFontSize() {
        setFontSize(answerFontSize - Self.fontSizeStep)
    }

    func increaseFontSize() {
        setFontSize(answerFontSize + Self.fontSizeStep)
    }

    private func setFontSize(_ size: CGFloat) {
        let clamped = min(max(size, Self.minimumAnswerFontSize), Self.maximumAnswerFontSize)
        guard clamped != answerFontSize else { return }
        answerFontSize = clamped
        UserDefaults.standard.set(Double(answerFontSize), forKey: "AnswerFontSize")
    }

    func show() {
        isVisible = true
    }

    func dismiss() {
        isVisible = false
        isSelecting = false
        selectionRect = .zero
        answer = ""
    }

    func startSelection(actionTitle: String = "Scan") {
        isVisible = false
        isSelecting = true
        selectionRect = lastSelectionRect
        selectionActionTitle = actionTitle
        answer = ""
    }

    func commitSelection(_ rect: CGRect) {
        selectionRect = rect
        if !rect.isEmpty { lastSelectionRect = rect }
    }
}
