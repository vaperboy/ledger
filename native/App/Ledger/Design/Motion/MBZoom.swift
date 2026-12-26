import SwiftUI

struct MBZoomID: Hashable, Sendable {
    let space: Namespace.ID
    let token: UUID
}

@MainActor
final class MBZoomTaps {
    static let shared = MBZoomTaps()
    static let window: TimeInterval = 1.2

    private struct Named: Hashable {
        let space: Namespace.ID
        let name: String
    }

    private var named: [Named: UUID] = [:]
    private var routes: [String: MBZoomID] = [:]
    private var last: (source: MBZoomID, at: Date)?

    func note(_ source: MBZoomID, at now: Date = Date()) {
        last = (source, now)
    }

    func register(_ name: String, _ source: MBZoomID) {
        named[Named(space: source.space, name: name)] = source.token
    }

    func press(_ name: String, in space: Namespace.ID?) {
        guard let space, let found = source(named: name, in: space) else { return }
        note(found)
    }

    func forget() {
        last = nil
    }

    func recent(now: Date = Date()) -> MBZoomID? {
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
        content.environment(\.mbZoomSpace, space)
    }
}

private struct MBZoomMark: ViewModifier {
    let source: MBZoomID
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.matchedTransitionSource(id: source, in: source.space) { shape in
            shape.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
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
