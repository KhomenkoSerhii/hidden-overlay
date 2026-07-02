import SwiftUI

/// Root view of the fullscreen overlay window — selection mode only.
/// The AI answer lives in its own small panel window (see ResultPanelView)
/// so everything outside it stays clickable.
struct OverlayView: View {
    @ObservedObject var model: OverlayModel
    var onScan: () -> Void

    var body: some View {
        ZStack {
            if model.isSelecting {
                SelectionOverlayView(model: model, onScan: onScan)
            }
        }
    }
}
