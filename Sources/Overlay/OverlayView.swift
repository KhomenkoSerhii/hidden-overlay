import SwiftUI

struct OverlayView: View {
    @ObservedObject var model: OverlayModel
    var onScan: () -> Void

    var body: some View {
        ZStack {
            // Selection overlay — full screen
            if model.isSelecting {
                SelectionOverlayView(model: model, onScan: onScan)
            }

            // Result panel — bottom trailing
            VStack(alignment: .leading, spacing: 0) {
                if model.isVisible {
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
                            ScrollView(.vertical, showsIndicators: true) {
                                Text(model.answer)
                                    .font(.system(size: 13))
                                    .foregroundColor(.white)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxHeight: 320)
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
                    .frame(width: 380)
                    .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottomTrailing)))
                    .animation(.spring(response: 0.25), value: model.isVisible)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(20)
        }
    }
}
