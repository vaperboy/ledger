import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct MBZoomID: Hashable, Sendable {
    let space: Namespace.ID
    let token: UUID
}

@MainActor
final class MBZoomSpot {
    var source: MBZoomID?
    var frame: CGRect = .zero
}

@MainActor
final class MBZoomTaps {
    static let shared = MBZoomTaps()
    static let window: TimeInterval = 1.2

    private struct Named: Hashable {
        let space: Namespace.ID
        let name: String
    }

    private struct Held {
        weak var spot: MBZoomSpot?
    }

    private var spots: [ObjectIdentifier: Held] = [:]
    private var finger: (point: CGPoint, at: Date)?
    private var named: [Named: UUID] = [:]
    private var routes: [String: MBZoomID] = [:]
    private var last: (source: MBZoomID, at: Date)?

    func note(_ source: MBZoomID, at now: Date = Date()) {
        last = (source, now)
    }

    func register(_ name: String, _ source: MBZoomID) {
        named[Named(space: source.space, name: name)] = source.token
    }

    func show(_ spot: MBZoomSpot) {
        spots[ObjectIdentifier(spot)] = Held(spot: spot)
    }

    func hide(_ spot: MBZoomSpot) {
        spots[ObjectIdentifier(spot)] = nil
    }

    func touch(at point: CGPoint, now: Date = Date()) {
        finger = (point, now)
    }

    func forget() {
        last = nil
        finger = nil
    }

    func touched(now: Date = Date()) -> MBZoomID? {
        guard let finger, now.timeIntervalSince(finger.at) < Self.window else { return nil }
        let under: [MBZoomSpot] = spots.values.compactMap { (held: Held) -> MBZoomSpot? in held.spot }
            .filter { (spot: MBZoomSpot) -> Bool in spot.frame.contains(finger.point) }
        return under.min { (a: MBZoomSpot, b: MBZoomSpot) -> Bool in a.frame.width * a.frame.height < b.frame.width * b.frame.height }?.source
    }

    func recent(now: Date = Date()) -> MBZoomID? {
        if let under = touched(now: now) { return under }
        guard let last, now.timeIntervalSince(last.at) < Self.window else { return nil }
        return last.source
    }

    func source(named name: String, in space: Namespace.ID) -> MBZoomID? {
        named[Named(space: space, name: name)].map { (token: UUID) -> MBZoomID in MBZoomID(space: space, token: token) }
    }

    func claim(_ route: NavRoute, still: Bool, now: Date = Date()) {
        guard !still, route.zooms, let found = recent(now: now) else {
            routes[route.key] = nil
            return
        }
        routes[route.key] = found
    }

    func claimed(_ route: NavRoute) -> MBZoomID? { routes[route.key] }
}

extension NavRoute {
    var zooms: Bool {
        switch self {
        case .newCompany: return false
        default: return !isFlowStep
        }
    }
}

private struct MBZoomSpaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

private struct MBZoomRoutedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var mbZoomRouted: Bool {
        get { self[MBZoomRoutedKey.self] }
        set { self[MBZoomRoutedKey.self] = newValue }
    }

    var mbZoomSpace: Namespace.ID? {
        get { self[MBZoomSpaceKey.self] }
        set { self[MBZoomSpaceKey.self] = newValue }
    }
}

private struct MBZoomScope: ViewModifier {
    @Namespace private var space

    func body(content: Content) -> some View {
        content
            .environment(\.mbZoomSpace, space)
            .background { MBZoomFinger().frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

private struct MBZoomMark: ViewModifier {
    let source: MBZoomID
    let radius: CGFloat
    @Environment(\.mbTabActive) private var active
    @State private var spot = MBZoomSpot()

    func body(content: Content) -> some View {
        content
            .matchedTransitionSource(id: source, in: source.space) { shape in
                shape.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
            .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (frame: CGRect) in spot.frame = frame }
            .onAppear { place(active) }
            .onChange(of: active) { (_: Bool, now: Bool) in place(now) }
            .onDisappear { MBZoomTaps.shared.hide(spot) }
    }

    private func place(_ shown: Bool) {
        spot.source = source
        if shown { MBZoomTaps.shared.show(spot) } else { MBZoomTaps.shared.hide(spot) }
    }
}

private final class MBZoomFingerRecognizer: UIGestureRecognizer {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { MBZoomTaps.shared.touch(at: touch.location(in: nil)) }
        state = .failed
    }
}

private final class MBZoomFingerView: UIView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window, window.gestureRecognizers?.contains(where: { $0 is MBZoomFingerRecognizer }) != true else { return }
        let watcher = MBZoomFingerRecognizer(target: nil, action: nil)
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesBegan = false
        watcher.delaysTouchesEnded = false
        window.addGestureRecognizer(watcher)
    }
}

private struct MBZoomFinger: UIViewRepresentable {
    func makeUIView(context: Context) -> MBZoomFingerView {
        let view = MBZoomFingerView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: MBZoomFingerView, context: Context) {}
}

private struct MBPressSource: ViewModifier {
    let pressed: Bool
    let radius: CGFloat
    @Environment(\.mbZoomSpace) private var space
    @State private var token = UUID()

    func body(content: Content) -> some View {
        if let space {
            let source = MBZoomID(space: space, token: token)
            content
                .modifier(MBZoomMark(source: source, radius: radius))
                .onChange(of: pressed) { (_: Bool, _: Bool) in MBZoomTaps.shared.note(source) }
        } else {
            content
        }
    }
}

private struct MBOpens: ViewModifier {
    let name: String
    let radius: CGFloat
    @Environment(\.mbZoomSpace) private var space
    @State private var token = UUID()

    func body(content: Content) -> some View {
        if let space {
            let source = MBZoomID(space: space, token: token)
            content
                .modifier(MBZoomMark(source: source, radius: radius))
                .onAppear { MBZoomTaps.shared.register(name, source) }
                .simultaneousGesture(TapGesture().onEnded {
                    MBZoomTaps.shared.register(name, source)
                    MBZoomTaps.shared.note(source)
                })
        } else {
            content
        }
    }
}

struct MBZoomPage: ViewModifier {
    @State private var source: MBZoomID?
    @Environment(\.mbZoomSpace) private var space
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    init(source: MBZoomID?) {
        _source = State(initialValue: source)
    }

    func body(content: Content) -> some View {
        if let source, source.space == space, !reduceMotion {
            content
                .navigationTransition(.zoom(sourceID: source, in: source.space))
                .mbEdgeCloseOnly()
        } else {
            content
        }
    }
}

private struct MBOpened: ViewModifier {
    let name: String?
    @Environment(\.mbZoomSpace) private var space

    func body(content: Content) -> some View {
        content.modifier(MBZoomPage(source: found))
    }

    private var found: MBZoomID? {
        guard let name else { return MBZoomTaps.shared.recent() }
        return space.flatMap { (s: Namespace.ID) -> MBZoomID? in MBZoomTaps.shared.source(named: name, in: s) }
    }
}

struct MBScreenZoom: ViewModifier {
    let pushed: Bool
    @Environment(\.mbZoomRouted) private var routed

    func body(content: Content) -> some View {
        if pushed && !routed {
            content.mbOpened()
        } else {
            content
        }
    }
}

private struct MBDepthFade: ViewModifier {
    let depth: Int
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: Double = 1

    func body(content: Content) -> some View {
        content
            .opacity(shown)
            .onChange(of: depth) { (_: Int, _: Int) in
                guard reduceMotion else { return }
                var cut = Transaction()
                cut.disablesAnimations = true
                withTransaction(cut) { shown = 0 }
                DispatchQueue.main.async {
                    withAnimation(MBMotion.fade) { shown = 1 }
                }
            }
    }
}

extension View {
    func mbZoomScope() -> some View { modifier(MBZoomScope()) }

    func mbPressSource(_ pressed: Bool, radius: CGFloat = MB.Radius.card) -> some View {
        modifier(MBPressSource(pressed: pressed, radius: radius))
    }

    func mbOpens(_ name: String, radius: CGFloat = MB.Radius.card) -> some View {
        modifier(MBOpens(name: name, radius: radius))
    }

    func mbOpened(from name: String? = nil) -> some View {
        modifier(MBOpened(name: name))
    }

    func mbDepthFade(_ depth: Int) -> some View { modifier(MBDepthFade(depth: depth)) }
}
