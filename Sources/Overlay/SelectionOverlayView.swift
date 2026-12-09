import SwiftUI
import AppKit

struct SelectionOverlayView: View {
    @ObservedObject var model: OverlayModel
    var onScan: () -> Void

    // Selection edges in SwiftUI local coordinates (top-left origin)
    @State private var selLeft:   CGFloat = 0
    @State private var selTop:    CGFloat = 0
    @State private var selRight:  CGFloat = 0
    @State private var selBottom: CGFloat = 0
    @State private var hasSelection = false

    // Single-gesture dispatch
    @State private var dragMode: DragMode = .none
    @State private var prevTranslation: CGSize = .zero

    private enum DragMode {
        case none, draw
        case move
        case topLeft, top, topRight
        case right, bottomRight, bottom, bottomLeft, left
    }

    private var selW: CGFloat { max(0, selRight - selLeft) }
    private var selH: CGFloat { max(0, selBottom - selTop) }
    private var midX: CGFloat { selLeft + selW / 2 }
    private var midY: CGFloat { selTop  + selH / 2 }
    private var selRect: CGRect { CGRect(x: selLeft, y: selTop, width: selW, height: selH) }
    private let handleTol: CGFloat = 18 // hit tolerance around each handle

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Dark overlay with cutout
                Color.black.opacity(0.45)
                    .allowsHitTesting(false)
                    .mask(
                        ZStack {
                            Rectangle()
                            if hasSelection && selW > 2 && selH > 2 {
                                Rectangle()
                                    .frame(width: selW, height: selH)
                                    .position(x: midX, y: midY)
                                    .blendMode(.destinationOut)
                            }
                        }
                        .compositingGroup()
                    )

                // Scan button — always visible
                Button(action: {
                    model.commitSelection(hasSelection ? selRect : .zero)
                    onScan()
                }) {
                    HStack(spacing: 8) {
                        Label(model.selectionActionTitle, systemImage: "viewfinder")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                        Text("⏎")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.2))
                            .cornerRadius(4)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(hasSelection ? Color.blue : Color.blue.opacity(0.5))
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .shadow(radius: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 32)

                if hasSelection {
                    // Border
                    Rectangle()
                        .strokeBorder(Color.blue, lineWidth: 1.5)
                        .frame(width: selW, height: selH)
                        .position(x: midX, y: midY)
                        .allowsHitTesting(false)

                    // Dimension label
                    if selW > 60 {
                        Text("\(Int(selW)) × \(Int(selH))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.75))
                            .cornerRadius(4)
                            .position(
                                x: clamp(midX, lo: 60, hi: geo.size.width - 60),
                                y: max(selTop - 16, 16)
                            )
                            .allowsHitTesting(false)
                    }

                    // Corner handles
                    handle(at: CGPoint(x: selLeft,  y: selTop),    size: 14)
                    handle(at: CGPoint(x: selRight, y: selTop),    size: 14)
                    handle(at: CGPoint(x: selLeft,  y: selBottom), size: 14)
                    handle(at: CGPoint(x: selRight, y: selBottom), size: 14)
                    // Edge handles
                    handle(at: CGPoint(x: midX,    y: selTop),    size: 9)
                    handle(at: CGPoint(x: midX,    y: selBottom), size: 9)
                    handle(at: CGPoint(x: selLeft,  y: midY),     size: 9)
                    handle(at: CGPoint(x: selRight, y: midY),     size: 9)

                }

                // Idle hint
                if !hasSelection {
                    VStack(spacing: 8) {
                        Image(systemName: "plus.viewfinder")
                            .font(.system(size: 32))
                            .foregroundColor(.white.opacity(0.8))
                        Text("Drag to select area")
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.7))
                        Text(model.selectionActionTitle == "Scan"
                             ? "Right-click or Enter to scan · Esc to cancel"
                             : "Right-click or Enter to save area · Esc to cancel")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .coordinateSpace(name: "overlay")
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("overlay"))
                    .onChanged { v in
                        if dragMode == .none {
                            dragMode = pickMode(at: v.startLocation, geo: geo)
                            prevTranslation = .zero
                        }
                        apply(v, geo: geo)
                    }
                    .onEnded { v in
                        apply(v, geo: geo)
                        if dragMode == .draw {
                            // Commit the drawn rect (ensure left<right, top<bottom)
                            let l = min(v.startLocation.x, v.location.x)
                            let t = min(v.startLocation.y, v.location.y)
                            let r = max(v.startLocation.x, v.location.x)
                            let b = max(v.startLocation.y, v.location.y)
                            selLeft = l; selTop = t; selRight = r; selBottom = b
                        }
                        hasSelection = selW > 5 && selH > 5
                        model.commitSelection(hasSelection ? selRect : .zero)
                        dragMode = .none
                        prevTranslation = .zero
                    }
            )
            .onContinuousHover(coordinateSpace: .named("overlay")) { phase in
                guard dragMode == .none else { return }
                switch phase {
                case .active(let p):
                    cursor(for: pickMode(at: p, geo: geo)).set()
                case .ended:
                    NSCursor.crosshair.set()
                }
            }
            .onAppear {
                NSCursor.crosshair.push()
                restoreSelection(in: geo.size)
            }
            .onDisappear { NSCursor.pop() }
        }
        .ignoresSafeArea()
    }

    // MARK: - Single-gesture dispatch

    private func pickMode(at p: CGPoint, geo: GeometryProxy) -> DragMode {
        guard hasSelection else { return .draw }
        // Ctrl + drag anywhere: resize from the corner nearest to the cursor,
        // no need to hit a small handle precisely
        if NSEvent.modifierFlags.contains(.control) {
            return nearestCorner(to: p)
        }
        let t = handleTol
        // Corners
        if near(p, CGPoint(x: selLeft,  y: selTop))    { return .topLeft }
        if near(p, CGPoint(x: selRight, y: selTop))    { return .topRight }
        if near(p, CGPoint(x: selLeft,  y: selBottom)) { return .bottomLeft }
        if near(p, CGPoint(x: selRight, y: selBottom)) { return .bottomRight }
        // Edges
        if near(p, CGPoint(x: midX,    y: selTop))    { return .top }
        if near(p, CGPoint(x: midX,    y: selBottom)) { return .bottom }
        if near(p, CGPoint(x: selLeft,  y: midY))     { return .left }
        if near(p, CGPoint(x: selRight, y: midY))     { return .right }
        // Interior → move
        if selRect.insetBy(dx: -t, dy: -t).contains(p) && selRect.insetBy(dx: t, dy: t).contains(p) {
            return .move
        }
        if selRect.contains(p) { return .move }
        return .draw
    }

    private func near(_ a: CGPoint, _ b: CGPoint) -> Bool {
        abs(a.x - b.x) < handleTol && abs(a.y - b.y) < handleTol
    }

    private func nearestCorner(to p: CGPoint) -> DragMode {
        let corners: [(DragMode, CGPoint)] = [
            (.topLeft,     CGPoint(x: selLeft,  y: selTop)),
            (.topRight,    CGPoint(x: selRight, y: selTop)),
            (.bottomLeft,  CGPoint(x: selLeft,  y: selBottom)),
            (.bottomRight, CGPoint(x: selRight, y: selBottom)),
        ]
        return corners.min { a, b in
            hypot(a.1.x - p.x, a.1.y - p.y) < hypot(b.1.x - p.x, b.1.y - p.y)
        }!.0
    }

    private func apply(_ v: DragGesture.Value, geo: GeometryProxy) {
        let W = geo.size.width, H = geo.size.height
        let loc = v.location
        let tx = v.translation.width  - prevTranslation.width
        let ty = v.translation.height - prevTranslation.height
        prevTranslation = v.translation

        switch dragMode {
        case .none: break

        case .draw:
            selLeft   = min(v.startLocation.x, loc.x)
            selTop    = min(v.startLocation.y, loc.y)
            selRight  = max(v.startLocation.x, loc.x)
            selBottom = max(v.startLocation.y, loc.y)
            hasSelection = true

        case .move:
            let w = selRight - selLeft, h = selBottom - selTop
            selLeft   = clamp(selLeft  + tx, lo: 0, hi: W - w)
            selTop    = clamp(selTop   + ty, lo: 0, hi: H - h)
            selRight  = selLeft + w
            selBottom = selTop  + h

        case .topLeft:
            selLeft = clamp(loc.x, lo: 0,     hi: selRight  - 20)
            selTop  = clamp(loc.y, lo: 0,     hi: selBottom - 20)
        case .top:
            selTop  = clamp(loc.y, lo: 0,     hi: selBottom - 20)
        case .topRight:
            selRight = clamp(loc.x, lo: selLeft  + 20, hi: W)
            selTop   = clamp(loc.y, lo: 0,            hi: selBottom - 20)
        case .right:
            selRight = clamp(loc.x, lo: selLeft  + 20, hi: W)
        case .bottomRight:
            selRight  = clamp(loc.x, lo: selLeft + 20, hi: W)
            selBottom = clamp(loc.y, lo: selTop  + 20, hi: H)
        case .bottom:
            selBottom = clamp(loc.y, lo: selTop  + 20, hi: H)
        case .bottomLeft:
            selLeft   = clamp(loc.x, lo: 0,         hi: selRight  - 20)
            selBottom = clamp(loc.y, lo: selTop + 20, hi: H)
        case .left:
            selLeft = clamp(loc.x, lo: 0, hi: selRight - 20)
        }
    }

    // MARK: - Visual handle

    @ViewBuilder
    private func handle(at pt: CGPoint, size: CGFloat = 10) -> some View {
        Circle()
            .fill(Color.blue)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.6), radius: 3)
            .position(pt)
            .allowsHitTesting(false)
    }

    // MARK: - Helpers

    /// Restore the previous session's selection so the user can re-scan the same area.
    private func restoreSelection(in size: CGSize) {
        let r = model.selectionRect
        guard r.width > 5, r.height > 5 else { return }
        selLeft   = clamp(r.minX, lo: 0, hi: size.width)
        selTop    = clamp(r.minY, lo: 0, hi: size.height)
        selRight  = clamp(r.maxX, lo: 0, hi: size.width)
        selBottom = clamp(r.maxY, lo: 0, hi: size.height)
        hasSelection = selW > 5 && selH > 5
    }

    private func cursor(for mode: DragMode) -> NSCursor {
        if #available(macOS 15.0, *) {
            switch mode {
            case .topLeft:     return .frameResize(position: .topLeft, directions: .all)
            case .topRight:    return .frameResize(position: .topRight, directions: .all)
            case .bottomLeft:  return .frameResize(position: .bottomLeft, directions: .all)
            case .bottomRight: return .frameResize(position: .bottomRight, directions: .all)
            case .top:         return .frameResize(position: .top, directions: .all)
            case .bottom:      return .frameResize(position: .bottom, directions: .all)
            case .left:        return .frameResize(position: .left, directions: .all)
            case .right:       return .frameResize(position: .right, directions: .all)
            case .move:        return .openHand
            case .none, .draw: return .crosshair
            }
        }
        switch mode {
        case .left, .right:  return .resizeLeftRight
        case .top, .bottom:  return .resizeUpDown
        case .move:          return .openHand
        default:             return .crosshair
        }
    }

    private func clamp(_ v: CGFloat, lo: CGFloat, hi: CGFloat) -> CGFloat {
        Swift.max(lo, Swift.min(hi, v))
    }
}
