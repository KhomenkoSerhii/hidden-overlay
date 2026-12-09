import SwiftUI
import AppKit

/// Content of the standalone answer panel window.
struct ResultPanelView: View {
    @ObservedObject var model: OverlayModel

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
                fontSizeControl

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
            .background(WindowDragArea())
            .help("Drag to move")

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
                ScrollView(.vertical, showsIndicators: true) {
                    Text(model.answer)
                        .font(.system(size: model.answerFontSize, design: .rounded))
                        .lineSpacing(max(3, model.answerFontSize * 0.2))
                        .foregroundColor(.white)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(.white.opacity(0.24))
                .padding(8)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 360, minHeight: 120)
    }

    private var fontSizeControl: some View {
        HStack(spacing: 0) {
            Button {
                model.decreaseFontSize()
            } label: {
                Text("A−")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .frame(width: 27, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.white.opacity(0.58))
            .disabled(!model.canDecreaseFontSize)
            .help("Зменшити текст · \(Int(model.answerFontSize)) pt")
            .accessibilityLabel("Зменшити розмір тексту")

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 1, height: 14)

            Button {
                model.increaseFontSize()
            } label: {
                Text("A+")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .frame(width: 27, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.white.opacity(0.72))
            .disabled(!model.canIncreaseFontSize)
            .help("Збільшити текст · \(Int(model.answerFontSize)) pt")
            .accessibilityLabel("Збільшити розмір тексту")
        }
        .background(Color.white.opacity(0.06), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}

/// Native drag surface behind the header. Header buttons remain clickable,
/// while its empty area and title can be used to move the borderless panel.
private struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}
