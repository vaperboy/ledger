import SwiftUI

private struct MBZoomNamespaceKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
private struct MBTravelKeyKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    var mbZoomNamespace: Namespace.ID? {
        get { self[MBZoomNamespaceKey.self] }
        set { self[MBZoomNamespaceKey.self] = newValue }
    }

    var mbTravelKey: String? {
        get { self[MBTravelKeyKey.self] }
        set { self[MBTravelKeyKey.self] = newValue }
    }
}

@MainActor @Observable
final class MBGrowRegistry {
    static let shared = MBGrowRegistry()
    private(set) var sources: Set<String> = []

    func add(_ key: String) { sources.insert(key) }
    func remove(_ key: String) { sources.remove(key) }
}

@MainActor @Observable
final class MBTravel {
    static let shared = MBTravel()

    struct Leg: Identifiable {
        var id: String
        var text: String
        var from: CGRect
        var to: CGRect
        var font: Font?
    }

    struct Flight {
        var token = UUID()
        var legs: [Leg]
        var reverse: Bool
        var ids: Set<String> { Set(legs.map(\.id)) }
    }

    var sources: [String: (frame: CGRect, text: String)] = [:]
    var targets: [String: CGRect] = [:]
    var fonts: [String: Font] = [:]
    var flight: Flight?

    func begin(key: String, reverse: Bool) {
        var legs: [Leg] = []
        for prefix in ["name-", "figure-"] {
            let id = prefix + key
            guard let s = sources[id], let t = targets[id], s.frame.height > 0, t.height > 0 else { continue }
            legs.append(Leg(id: id, text: s.text, from: s.frame, to: t, font: fonts[id]))
        }
        guard !legs.isEmpty else { return }
        let f = Flight(legs: legs, reverse: reverse)
        flight = f
        let token = f.token
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.46 / MBMotion.speed))
            if flight?.token == token { flight = nil }
        }
    }

    func beginWhenReady(key: String) {
        Task { @MainActor in
            for _ in 0..<20 {
                if targets["name-" + key] != nil || targets["figure-" + key] != nil { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
            begin(key: key, reverse: false)
        }
    }
}

struct MBTravelLayer: View {
    private var travel = MBTravel.shared
    @State private var goToken: UUID?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let f = travel.flight {
                let at: Bool = goToken == f.token
                ForEach(f.legs) { (leg: MBTravel.Leg) in
                    let start: CGRect = f.reverse ? leg.to : leg.from
                    let end: CGRect = f.reverse ? leg.from : leg.to
                    let rect: CGRect = at ? end : start
                    let ratio: CGFloat = leg.to.height > 0 ? leg.from.height / leg.to.height : 1
                    let scale: CGFloat = f.reverse ? (at ? ratio : 1) : (at ? 1 : ratio)
                    copy(leg)
                        .fixedSize()
                        .scaleEffect(scale)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(MBMotion.zoom, value: goToken)
        .onChange(of: travel.flight?.token) { _, token in
            guard let token else { return }
            Task { @MainActor in
                await Task.yield()
                goToken = token
            }
        }
    }

    @ViewBuilder private func copy(_ leg: MBTravel.Leg) -> some View {
        if let font = leg.font {
            Text(leg.text).font(font).foregroundStyle(MB.ink).lineLimit(1)
        } else {
            Text(leg.text).mbText(.screenTitle).lineLimit(1)
        }
    }
}

private struct MBTravelSource: ViewModifier {
    var id: String
    var text: String
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (new: CGRect) in
                frame = new
                MBTravel.shared.sources[id] = (frame: new, text: text)
            }
            .onChange(of: text) { _, new in
                MBTravel.shared.sources[id] = (frame: frame, text: new)
            }
    }
}

private struct MBTravelTarget: ViewModifier {
    var id: String?
    var font: Font?

    func body(content: Content) -> some View {
        content
            .opacity(id.map { (key: String) -> Bool in MBTravel.shared.flight?.ids.contains(key) == true } == true ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (new: CGRect) in
                guard let id else { return }
                MBTravel.shared.targets[id] = new
                MBTravel.shared.fonts[id] = font
            }
    }
}

private struct MBGrowSource: ViewModifier {
    @Environment(\.mbZoomNamespace) private var ns
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var route: NavRoute
    var slot: String

    private var sourceID: String { route.key + (slot.isEmpty ? "" : "#" + slot) }

    @ViewBuilder func body(content: Content) -> some View {
        if let ns, !reduceMotion {
            content
                .matchedTransitionSource(id: sourceID, in: ns) { (c: EmptyMatchedTransitionSourceConfiguration) in
                    c.clipShape(.rect(cornerRadius: 14)).background(MB.cardBottom)
                }
                .onAppear { MBGrowRegistry.shared.add(sourceID) }
                .onDisappear { MBGrowRegistry.shared.remove(sourceID) }
        } else {
            content
        }
    }
}

private struct MBGrowDestination: ViewModifier {
    @Environment(\.mbZoomNamespace) private var ns
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var route: NavRoute
    @State private var sourceKnown: Bool
    @State private var sourceID: String
    @State private var appeared = false
    @State private var floodDone = false

    init(route: NavRoute, slot: String) {
        self.route = route
        let id: String = route.key + (slot.isEmpty ? "" : "#" + slot)
        _sourceID = State(initialValue: id)
        _sourceKnown = State(initialValue: MBGrowRegistry.shared.sources.contains(id))
    }

    private var grows: Bool { sourceKnown && !reduceMotion && ns != nil }

    private var flood: Color? {
        switch route {
        case .app(let a): return a.mbAccent.color
        case .company, .companyAt, .companyPart: return MB.cardBottom
        default: return nil
        }
    }

    @ViewBuilder func body(content: Content) -> some View {
        if grows, let ns {
            content
                .navigationTransition(.zoom(sourceID: sourceID, in: ns))
                .overlay {
                    if let flood, !floodDone {
                        Rectangle()
                            .fill(flood)
                            .ignoresSafeArea()
                            .allowsHitTesting(false)
                            .keyframeAnimator(initialValue: 1.0, trigger: appeared) { v, o in
                                v.opacity(o)
                            } keyframes: { _ in
                                KeyframeTrack {
                                    LinearKeyframe(1.0, duration: 0.168)
                                    LinearKeyframe(0.0, duration: 0.189)
                                }
                            }
                    }
                }
                .onAppear { arrive() }
                .onDisappear {
                    MBHaptics.play(.close)
                    MBTravel.shared.begin(key: route.key, reverse: true)
                }
        } else if reduceMotion {
            content
                .transition(.opacity)
                .transaction { $0.disablesAnimations = true }
        } else {
            content
        }
    }

    private func arrive() {
        appeared = true
        MBTravel.shared.beginWhenReady(key: route.key)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.38))
            MBHaptics.play(.open)
            floodDone = true
        }
    }
}

private struct MBGrowDestinationHost: ViewModifier {
    @Environment(GameStore.self) private var store
    var route: NavRoute

    func body(content: Content) -> some View {
        content.modifier(MBGrowDestination(route: route, slot: store.zoomSlots[route.key] ?? ""))
    }
}

private struct MBPageUnder: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var tab: AppTab

    func body(content: Content) -> some View {
        let under: Bool = store.depth(tab) > 0 && !reduceMotion
        content
            .scaleEffect(under ? 1.04 : 1)
            .overlay { Color.black.opacity(under ? 0.3 : 0).ignoresSafeArea().allowsHitTesting(false) }
            .animation(MBMotion.zoom, value: under)
            .mbTabLive()
    }
}

extension View {
    func mbGrowSource(_ route: NavRoute, slot: String = "") -> some View { modifier(MBGrowSource(route: route, slot: slot)) }
    func mbGrowDestination(_ route: NavRoute) -> some View { modifier(MBGrowDestinationHost(route: route)) }
    func mbPageUnder(_ tab: AppTab) -> some View { modifier(MBPageUnder(tab: tab)) }
    func mbTravelSource(id: String, text: String) -> some View { modifier(MBTravelSource(id: id, text: text)) }
    func mbTravelTarget(id: String?, font: Font? = nil) -> some View { modifier(MBTravelTarget(id: id, font: font)) }
}

extension View {
    @ViewBuilder func mbZoomTransition(_ sourceID: some Hashable, in ns: Namespace.ID?) -> some View {
        if let ns {
            navigationTransition(.zoom(sourceID: sourceID, in: ns))
        } else {
            self
        }
    }
}
