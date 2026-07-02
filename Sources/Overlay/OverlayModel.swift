import Foundation

@MainActor
final class OverlayModel: ObservableObject {
    @Published var answer: String = ""
    @Published var isLoading: Bool = false
    @Published var isVisible: Bool = false
    @Published var isSelecting: Bool = false
    @Published var selectionRect: CGRect = .zero
    /// Last committed selection, survives dismiss so the next session can restore it.
    var lastSelectionRect: CGRect = .zero

    func show() {
        isVisible = true
    }

    func dismiss() {
        isVisible = false
        isSelecting = false
        selectionRect = .zero
        answer = ""
    }

    func startSelection() {
        isVisible = false
        isSelecting = true
        selectionRect = lastSelectionRect
        answer = ""
    }

    func commitSelection(_ rect: CGRect) {
        selectionRect = rect
        if !rect.isEmpty { lastSelectionRect = rect }
    }
}
