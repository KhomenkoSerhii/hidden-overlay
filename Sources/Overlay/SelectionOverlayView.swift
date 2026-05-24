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
                    model.selectionRect = hasSelection ? selRect : .zero
                    onScan()
                }) {
                    Label("Scan", systemImage: "viewfinder")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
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
                    handle(at: CGPoint(x: selLeft,  y: selTop))
                    handle(at: CGPoint(x: selRight, y: selTop))
                    handle(at: CGPoint(x: selLeft,  y: selBottom))
                    handle(at: CGPoint(x: selRight, y: selBottom))
                    // Edge handles
                    handle(at: CGPoint(x: midX,    y: selTop),    size: 8)
                    handle(at: CGPoint(x: midX,    y: selBottom), size: 8)
                    handle(at: CGPoint(x: selLeft,  y: midY),     size: 8)
                    handle(at: CGPoint(x: selRight, y: midY),     size: 8)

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
                        Text("Esc to cancel")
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
                        dragMode = .none
                        prevTranslation = .zero
                    }
            )
            .onAppear  { NSCursor.crosshair.push() }
            .onDisappear { NSCursor.pop() }
        }
        .ignoresSafeArea()
    }

    // MARK: - Single-gesture dispatch

    private func pickMode(at p: CGPoint, geo: GeometryProxy) -> DragMode {
        guard hasSelection else { return .draw }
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
            .fill(Color.white)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.blue, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 2)
            .position(pt)
            .allowsHitTesting(false)
    }

    // MARK: - Helpers

    private func clamp(_ v: CGFloat, lo: CGFloat, hi: CGFloat) -> CGFloat {
        Swift.max(lo, Swift.min(hi, v))
    }
}
