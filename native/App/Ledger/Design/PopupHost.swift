import SwiftUI
import UIKit
import Combine

enum PopupDraw {
    case card(title: String, size: CenterSheetSize, category: PopupCategory? = nil, tone: PopupTone? = nil, palette: OutsidePalette? = nil)
    case sheet(title: String, detent: MBSheetDetent, bleed: Bool)
    case raw
}

struct PopupEntry {
    var key: String
    var seq: Int
    var priority: PopupPriority
    var draw: PopupDraw
    var content: () -> AnyView
    var onClose: () -> Void
    var item: PopupQueue.Item { PopupQueue.Item(key: key, priority: priority, seq: seq) }
}

final class PopupHost: ObservableObject {
    private static var counter = 0

    @Published private(set) var entries: [String: PopupEntry] = [:]
    @Published private(set) var claims = 0
    private(set) weak var parentHost: PopupHost?
    private var holdsClaim = false
    private var parentLink: AnyCancellable?

    func claim() { claims += 1 }
    func release() { claims = max(0, claims - 1) }

    func attach(to above: PopupHost?) {
        guard !holdsClaim, let above, above !== self else { return }
        parentHost = above
        holdsClaim = true
        above.claim()
        parentLink = above.objectWillChange.sink { [weak self] (_: Void) in self?.objectWillChange.send() }
    }

    func detach() {
        parentLink = nil
        if holdsClaim { holdsClaim = false; parentHost?.release() }
        parentHost = nil
    }

    deinit {
        if holdsClaim, let above = parentHost {
            DispatchQueue.main.async { above.release() }
        }
    }

    func gathered() -> [PopupEntry] {
        Array(entries.values) + (parentHost?.gathered() ?? [])
    }

    func drawnEntries() -> [PopupEntry] {
        claims > 0 ? [] : gathered()
    }

    private static func nextSeq() -> Int { counter += 1; return counter }

    func upsert(key: String, priority: PopupPriority, draw: PopupDraw, content: @escaping () -> AnyView, onClose: @escaping () -> Void) {
        let seq: Int = entries[key]?.seq ?? PopupHost.nextSeq()
        entries[key] = PopupEntry(key: key, seq: seq, priority: priority, draw: draw, content: content, onClose: onClose)
    }

    var hasVisible: Bool { !drawnEntries().isEmpty }

    func remove(_ key: String) {
        if entries[key] != nil { entries[key] = nil }
    }
}

private struct PopupHostKey: EnvironmentKey { static let defaultValue: PopupHost? = nil }
extension EnvironmentValues {
    var popupHost: PopupHost? {
        get { self[PopupHostKey.self] }
        set { self[PopupHostKey.self] = newValue }
    }
}

private struct OutcomeStoreKey: EnvironmentKey { static let defaultValue: GameStore? = nil }
extension EnvironmentValues {
    var outcomeStore: GameStore? {
        get { self[OutcomeStoreKey.self] }
        set { self[OutcomeStoreKey.self] = newValue }
    }
}

private struct PopupCloseKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }
extension EnvironmentValues {
    var popupClose: (() -> Void)? {
        get { self[PopupCloseKey.self] }
        set { self[PopupCloseKey.self] = newValue }
    }
}

@Observable final class PopupContentBox {
    @ObservationIgnored var make: () -> AnyView = { AnyView(EmptyView()) }
    @ObservationIgnored var close: () -> Void = {}
    var revision: Int = 0
    @ObservationIgnored private var refreshQueued = false

    func queueRefresh() {
        guard !refreshQueued else { return }
        refreshQueued = true
        DispatchQueue.main.async { self.refreshQueued = false; self.revision &+= 1 }
    }
}

struct PopupBoxView: View {
    let box: PopupContentBox
    var body: some View { let _ = box.revision; box.make() }
}

struct PopupSignature: Equatable {
    var key: String
    var active: Bool
    var priority: PopupPriority
    var draw: String
}

extension PopupDraw {
    var signature: String {
        switch self {
        case .raw: return "raw"
        case .card(let t, let sz, let c, let tn, let p): return "card|\(t)|\(sz)|\(String(describing: c))|\(String(describing: tn))|\(String(describing: p))"
        case .sheet(let t, let d, let bleed): return "sheet|\(t)|\(d)|\(bleed)"
        }
    }
}

struct PopupHostLayer: View {
    @ObservedObject var host: PopupHost

    static func topKey(of entries: [PopupEntry]) -> String? {
        let sorted: [PopupEntry] = entries.sorted { (a: PopupEntry, b: PopupEntry) -> Bool in a.seq < b.seq }
        return PopupQueue.visible(sorted.map { (e: PopupEntry) -> PopupQueue.Item in e.item })
    }

    static func drawnKeys(_ host: PopupHost) -> [String] {
        topKey(of: host.drawnEntries()).map { (k: String) -> [String] in [k] } ?? []
    }

    var body: some View {
        let all: [PopupEntry] = host.drawnEntries()
        let top: String? = Self.topKey(of: all)
        let topEntry: PopupEntry? = all.first { (e: PopupEntry) -> Bool in e.key == top }
        return ZStack {
            if top != nil {
                MB.scrim.ignoresSafeArea().allowsHitTesting(false).transition(.opacity.animation(.easeOut(duration: 0.2)))
            }
            if let e = topEntry {
                entryView(e).id(e.key).transition(transition(for: e)).zIndex(1)
            }
        }
        .animation(nil, value: top)
        .onChange(of: top) { (_: String?, new: String?) in
            if let e = all.first(where: { (x: PopupEntry) -> Bool in x.key == new }) { Self.feel(for: e) }
        }
    }

    private func transition(for e: PopupEntry) -> AnyTransition {
        if case .sheet = e.draw { return .mbSheet }
        return e.priority == .celebration ? .mbReward : .mbCard
    }

    private static func registration(_ key: String) -> String {
        guard let bar = key.firstIndex(of: "|") else { return key }
        return String(key[key.index(after: bar)...])
    }

    private static func feel(for e: PopupEntry) {
        if case .sheet = e.draw { opens(); return }
        let k: String = registration(e.key)
        if k == "error" { MBHaptics.play(.refuse) }
        else if k.hasPrefix("alert-") { MBHaptics.play(.alarm) }
        else if k.hasPrefix("home-alert-") {
            var bad = false
            if case .card(_, _, _, let tone, _) = e.draw { bad = tone == .danger }
            MBHaptics.play(bad ? .alarm : .cardLand)
        }
        else if k.hasPrefix("decision-") || k.hasPrefix("home-decision-") || k.hasPrefix("review-") { MBHaptics.play(.cardLand) }
        else if k.hasPrefix("outcome-") { MBHaptics.play(.outcomeGood) }
        else if k.hasPrefix("celebration-") || k.hasPrefix("unlock-") { MBHaptics.play(.rewardRise) }
        else if k.hasPrefix("confirm-") { opens() }
    }

    private static func opens() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(380))
            MBHaptics.play(.open)
        }
    }

    @ViewBuilder private func entryView(_ e: PopupEntry) -> some View {
        entryBody(e).environment(\.popupPriority, e.priority)
    }

    @ViewBuilder private func entryBody(_ e: PopupEntry) -> some View {
        switch e.draw {
        case .card(let title, let size, let category, let tone, let palette):
            if let palette {
                CenterSheetFrame(onClose: e.onClose, title: title, size: size, category: category, tone: tone) { e.content().environment(\.popupClose, e.onClose) }
                    .environment(\.outsidePalette, palette)
            } else {
                CenterSheetFrame(onClose: e.onClose, title: title, size: size, category: category, tone: tone) { e.content().environment(\.popupClose, e.onClose) }
            }
        case .sheet(let title, let detent, let bleed):
            MBSheet(title: title, detent: detent, bleed: bleed, onClose: e.onClose) { e.content() }
        case .raw:
            e.content().environment(\.popupClose, e.onClose)
        }
    }
}

final class PopupRegistrationRef {
    weak var host: PopupHost?
    var key: String?
}

struct PopupRegistration: UIViewRepresentable {
    let ref: PopupRegistrationRef

    final class Coordinator {
        let ref: PopupRegistrationRef
        init(ref: PopupRegistrationRef) { self.ref = ref }
    }

    func makeCoordinator() -> Coordinator { Coordinator(ref: ref) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.isHidden = true
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        if let k = coordinator.ref.key { coordinator.ref.host?.remove(k) }
        coordinator.ref.key = nil
    }
}

private struct PopupHostModifier: ViewModifier {
    @Environment(\.popupHost) private var parent
    @StateObject private var host = PopupHost()

    func body(content: Content) -> some View {
        content
            .overlay { PopupHostLayer(host: host) }
            .environment(\.popupHost, host)
            .onAppear { host.attach(to: parent) }
            .onDisappear { host.detach() }
    }
}

struct PopupCarriedEnvironment: ViewModifier {
    var insideCard: Bool
    var markerBudget: MarkerBudget?
    var markerPageActive: Bool
    var tabBarClearance: CGFloat
    var openHire: ((HireRequest) -> Void)?
    var hidesRootBack: Bool

    func body(content: Content) -> some View {
        content
            .environment(\.insideCard, insideCard)
            .environment(\.markerBudget, markerBudget)
            .environment(\.markerPageActive, markerPageActive)
            .environment(\.tabBarClearance, tabBarClearance)
            .environment(\.openHire, openHire)
            .environment(\.hidesRootBack, hidesRootBack)
    }
}

struct HostedPopupModifier<Card: View>: ViewModifier {
    @Environment(\.popupHost) private var host
    @Environment(\.outsidePalette) private var palette
    @Environment(\.insideCard) private var insideCard
    @Environment(\.markerBudget) private var markerBudget
    @Environment(\.markerPageActive) private var markerPageActive
    @Environment(\.tabBarClearance) private var tabBarClearance
    @Environment(\.openHire) private var openHire
    @Environment(\.hidesRootBack) private var hidesRootBack
    @State private var box = PopupContentBox()
    @State private var registered: String?
    @State private var uid = UUID().uuidString
    @State private var ref = PopupRegistrationRef()
    var key: String
    var priority: PopupPriority
    var active: Bool
    var draw: PopupDraw
    var onClose: () -> Void
    var onDismiss: (() -> Void)?
    var card: () -> Card

    init(key: String, priority: PopupPriority, active: Bool, draw: PopupDraw, onClose: @escaping () -> Void, onDismiss: (() -> Void)?, card: @escaping () -> Card) {
        self.key = key
        self.priority = priority
        self.active = active
        self.draw = draw
        self.onClose = onClose
        self.onDismiss = onDismiss
        self.card = card
    }

    func body(content view: Content) -> some View {
        let p: OutsidePalette = palette
        let make: () -> Card = card
        let carried: PopupCarriedEnvironment = PopupCarriedEnvironment(insideCard: insideCard, markerBudget: markerBudget, markerPageActive: markerPageActive,
                                                                       tabBarClearance: tabBarClearance, openHire: openHire, hidesRootBack: hidesRootBack)
        var drawn: PopupDraw = draw
        if case .card(let t, let s, let c, let tn, _) = draw { drawn = .card(title: t, size: s, category: c, tone: tn, palette: p) }
        box.make = { AnyView(make().environment(\.outsidePalette, p).modifier(carried)) }
        box.close = onClose
        if registered != nil { box.queueRefresh() }
        return view
            .background(PopupRegistration(ref: ref))
            .onChange(of: PopupSignature(key: key, active: active, priority: priority, draw: drawn.signature), initial: true) { old, new in
                guard let host else { return }
                ref.host = host
                let full: String = uid + "|" + new.key
                if let r = registered, r != full || !new.active { host.remove(r); registered = nil; ref.key = nil }
                if new.active {
                    let begin = Perf.begin(.popupShow)
                    host.upsert(key: full, priority: new.priority, draw: drawn, content: { [box] in AnyView(PopupBoxView(box: box)) }, onClose: { [box] in box.close() })
                    registered = full
                    ref.key = full
                    DispatchQueue.main.async { Perf.end(.popupShow, begin) }
                } else if old.active { onDismiss?() }
            }
    }
}

extension View {
    func popupHost() -> some View { modifier(PopupHostModifier()) }

    func hostedPopup<Content: View>(key: String, priority: PopupPriority, active: Bool, onClose: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(HostedPopupModifier(key: key, priority: priority, active: active, draw: .raw, onClose: onClose, onDismiss: nil, card: content))
    }
}
