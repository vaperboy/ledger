import SwiftUI
import UIKit

@MainActor @Observable
final class MBPagerGate {
    var held = false
}

private struct MBPagerGateKey: EnvironmentKey {
    static let defaultValue: MBPagerGate? = nil
}

extension EnvironmentValues {
    var mbPagerGate: MBPagerGate? {
        get { self[MBPagerGateKey.self] }
        set { self[MBPagerGateKey.self] = newValue }
    }
}

enum MBScreenEdge {
    static let width: CGFloat = 32

    static func belongsToBack(startX: CGFloat) -> Bool { startX < width }
}

private struct MBHorizontalDragModifier: ViewModifier {
    let onMove: (CGFloat) -> Void
    let onEnd: () -> Void

    @Environment(\.mbPagerGate) private var gate
    @State private var origin: CGPoint?
    @State private var horizontal: Bool?
    @State private var left: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).minX } action: { (x: CGFloat) in left = x }
            .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { (drag: DragGesture.Value) in
                    if MBScreenEdge.belongsToBack(startX: left + drag.startLocation.x) { return }
                    if origin != drag.startLocation {
                        origin = drag.startLocation
                        horizontal = nil
                    }
                    if horizontal == nil {
                        let across: CGFloat = abs(drag.translation.width)
                        let along: CGFloat = abs(drag.translation.height)
                        guard max(across, along) >= 6 else { return }
                        horizontal = across > along
                        if horizontal == true { gate?.held = true }
                    }
                    if horizontal == true { onMove(drag.location.x) }
                }
                .onEnded { (drag: DragGesture.Value) in
                    if MBScreenEdge.belongsToBack(startX: left + drag.startLocation.x) { return }
                    let tapped: Bool = horizontal == nil
                    let claimed: Bool = horizontal != false
                    origin = nil
                    horizontal = nil
                    gate?.held = false
                    if tapped { onMove(drag.location.x) }
                    if claimed { onEnd() }
                }
        )
    }
}

extension View {
    func mbHorizontalDrag(onMove: @escaping (CGFloat) -> Void, onEnd: @escaping () -> Void = {}) -> some View {
        modifier(MBHorizontalDragModifier(onMove: onMove, onEnd: onEnd))
    }
}

struct MBDirectionLock: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ uiView: Probe, context: Context) { uiView.lock() }

    final class Probe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            lock()
        }

        func lock() {
            var node: UIView? = superview
            while let view = node {
                if let scroll = view as? UIScrollView {
                    scroll.isDirectionalLockEnabled = true
                    return
                }
                node = view.superview
            }
        }
    }
}

struct MBNoTopBounce: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ uiView: Probe, context: Context) { uiView.attach() }

    final class Probe: UIView {
        private var watch: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        func attach() {
            guard watch == nil else { return }
            var node: UIView? = superview
            while let view = node {
                if let scroll = view as? UIScrollView {
                    watch = scroll.observe(\.contentOffset, options: [.new]) { (s: UIScrollView, _) in
                        let floor: CGFloat = -s.adjustedContentInset.top
                        if s.contentOffset.y < floor { s.contentOffset.y = floor }
                    }
                    return
                }
                node = view.superview
            }
        }
    }
}
