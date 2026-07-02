import SwiftUI
import AppKit

/// Content of the standalone answer panel window.
struct ResultPanelView: View {
    @ObservedObject var model: OverlayModel

    /// Nearly full screen height, so long answers rarely need scrolling.
    private var maxAnswerHeight: CGFloat {
        let screenHeight = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
        return screenHeight - 140 // panel chrome + screen margins
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                Circle()
                    .fill(model.isLoading ? Color.yellow : Color.green)
                    .frame(width: 8, height: 8)
                Text(model.isLoading ? "Analyzing…" : "AI Answer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                if !model.isLoading && !model.answer.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(model.answer, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                    .help("Copy answer")
                }
                Button {
                    model.dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }

            if model.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .scaleEffect(0.6)
                        .tint(.white)
                    Text("Reading screen…")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.5))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else if !model.answer.isEmpty {
                // Hidden copy gives the container the text's real height (clamped
                // below), so the panel window grows with the answer; a ScrollView
                // alone reports no intrinsic height and the window stays short.
                Text(model.answer)
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .overlay(
                        ScrollView(.vertical, showsIndicators: true) {
                            Text(model.answer)
                                .font(.system(size: 13))
                                .foregroundColor(.white)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    )
                    .frame(maxHeight: maxAnswerHeight)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.black.opacity(0.88))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
        .frame(width: 520)
    }
}
