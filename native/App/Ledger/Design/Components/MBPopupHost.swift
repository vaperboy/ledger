import SwiftUI
import UIKit
import Combine

enum MBPopupPriority: Int, Comparable, CaseIterable {
    case confirm = 0
    case decision = 1
    case alert = 2
    case notice = 3
    case report = 4
    case celebration = 5
    case panel = 6

    static func < (a: MBPopupPriority, b: MBPopupPriority) -> Bool { a.rawValue < b.rawValue }

    var isStack: Bool { self == .confirm || self == .panel }
}

struct MBPopupQueue: Equatable {
    struct Item: Equatable {
        var key: String
        var priority: MBPopupPriority
        var seq: Int
    }

    private(set) var items: [Item] = []

    mutating func upsert(key: String, priority: MBPopupPriority, seq: Int) {
        if let i = items.firstIndex(where: { (x: Item) -> Bool in x.key == key }) {
            items[i].priority = priority
        } else {
            items.append(Item(key: key, priority: priority, seq: seq))
        }
    }

    mutating func remove(key: String) {
        items.removeAll { (x: Item) -> Bool in x.key == key }
    }

    var ordered: [Item] { MBPopupQueue.order(items) }
    var visibleKey: String? { MBPopupQueue.visible(items) }

    static func order(_ items: [Item]) -> [Item] {
        items.sorted { (a: Item, b: Item) -> Bool in
            if a.priority != b.priority { return a.priority < b.priority }
            return a.priority.isStack ? a.seq > b.seq : a.seq < b.seq
        }
    }

    static func visible(_ items: [Item]) -> String? { order(items).first?.key }
}


enum MBPopupDraw {
    case drawer(title: String, detent: MBSheetDetent, bleed: Bool, paper: Bool)
    case raw
}

struct MBPopupEntry {
    var key: String
    var seq: Int
    var priority: MBPopupPriority
    var draw: MBPopupDraw
    var area: MBArea
    var phone: MBAppLook?
    var player: PlayerLook?
    var content: () -> AnyView
    var onClose: () -> Void
    var item: MBPopupQueue.Item { MBPopupQueue.Item(key: key, priority: priority, seq: seq) }
}

final class MBPopupHost: ObservableObject {
    private static var counter = 0

    @Published private(set) var entries: [String: MBPopupEntry] = [:]
    @Published private(set) var claims = 0
    private(set) weak var parentHost: MBPopupHost?
    private var holdsClaim = false
    private var parentLink: AnyCancellable?

    func claim() { claims += 1 }
    func release() { claims = max(0, claims - 1) }

    func attach(to above: MBPopupHost?) {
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

    func gathered() -> [MBPopupEntry] {
        Array(entries.values) + (parentHost?.gathered() ?? [])
    }

    func drawnEntries() -> [MBPopupEntry] {
        claims > 0 ? [] : gathered()
    }

    private static func nextSeq() -> Int { counter += 1; return counter }

    func upsert(key: String, priority: MBPopupPriority, draw: MBPopupDraw, area: MBArea, phone: MBAppLook? = nil, player: PlayerLook? = nil, content: @escaping () -> AnyView, onClose: @escaping () -> Void) {
        let seq: Int = entries[key]?.seq ?? MBPopupHost.nextSeq()
        entries[key] = MBPopupEntry(key: key, seq: seq, priority: priority, draw: draw, area: area, phone: phone, player: player, content: content, onClose: onClose)
    }

    var hasVisible: Bool { !drawnEntries().isEmpty }

    func remove(_ key: String) {
        if entries[key] != nil { entries[key] = nil }
    }
}

private struct MBPopupHostKey: EnvironmentKey { static let defaultValue: MBPopupHost? = nil }
extension EnvironmentValues {
    var mbPopupHost: MBPopupHost? {
        get { self[MBPopupHostKey.self] }
        set { self[MBPopupHostKey.self] = newValue }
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

@Observable final class MBPopupBox {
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

struct MBPopupBoxView: View {
    let box: MBPopupBox
    var body: some View { let _ = box.revision; box.make() }
}

struct MBPopupSignature: Equatable {
    var key: String
    var active: Bool
    var priority: MBPopupPriority
    var draw: String
    var area: MBArea
    var phone: MBAppLook?
    var player: PlayerLook?
}

extension MBPopupDraw {
    var isCard: Bool {
        if case .raw = self { return true }
        return false
    }

    var signature: String {
        switch self {
        case .raw: return "raw"
        case .drawer(let t, let d, let bleed, let paper): return "sheet|\(t)|\(d)|\(bleed)|\(paper)"
        }
    }
}

struct MBPopupLayer: View {
    @ObservedObject var host: MBPopupHost

    static func topKey(of entries: [MBPopupEntry]) -> String? {
        let sorted: [MBPopupEntry] = entries.sorted { (a: MBPopupEntry, b: MBPopupEntry) -> Bool in a.seq < b.seq }
        return MBPopupQueue.visible(sorted.map { (e: MBPopupEntry) -> MBPopupQueue.Item in e.item })
    }

    static func stack(of entries: [MBPopupEntry]) -> [MBPopupEntry] {
        guard let top = topKey(of: entries) else { return [] }
        let confirming: Bool = entries.contains { (e: MBPopupEntry) -> Bool in e.key == top && e.priority == .confirm }
        let beneath: [MBPopupEntry] = entries
            .filter { (e: MBPopupEntry) -> Bool in e.key != top && (e.priority == .panel || (confirming && e.priority == .decision && !e.draw.isCard)) }
            .sorted { (a: MBPopupEntry, b: MBPopupEntry) -> Bool in a.seq < b.seq }
        return beneath + entries.filter { (e: MBPopupEntry) -> Bool in e.key == top }
    }

    static func drawnKeys(_ host: MBPopupHost) -> [String] {
        stack(of: host.drawnEntries()).map { (e: MBPopupEntry) -> String in e.key }
    }

    var body: some View {
        let all: [MBPopupEntry] = host.drawnEntries()
        let top: String? = Self.topKey(of: all)
        let drawn: [MBPopupEntry] = Self.stack(of: all)
        let depth: Double = Double(drawn.count)
        let card: MBPopupEntry? = all.first { (x: MBPopupEntry) -> Bool in x.key == top && x.draw.isCard }
        return ZStack {
            if top != nil {
                MB.scrim.ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { card?.onClose() }
                    .allowsHitTesting(card != nil)
                    .accessibilityHidden(true)
                    .transition(.opacity.animation(MBMotion.timed(.easeOut, MBMotion.quick))).zIndex(depth - 0.5)
            }
            ForEach(Array(drawn.enumerated()), id: \.element.key) { (layer: EnumeratedSequence<[MBPopupEntry]>.Element) in
                let e: MBPopupEntry = layer.element
                let n: Int = layer.offset
                let covered: Bool = e.key != top
                entryView(e)
                    .allowsHitTesting(!covered)
                    .accessibilityHidden(true, isEnabled: covered)
                    .transition(transition(for: e))
                    .zIndex(covered ? Double(n) : depth)
            }
        }
        .animation(MBMotion.enter, value: drawn.map { (e: MBPopupEntry) -> String in e.key })
        .onChange(of: top) { (_: String?, new: String?) in
            MBInputGate.shared.lock()
            if let e = all.first(where: { (x: MBPopupEntry) -> Bool in x.key == new }) { Self.feel(for: e) }
        }
    }

    private func transition(for e: MBPopupEntry) -> AnyTransition {
        if case .drawer(_, let detent, _, _) = e.draw {
            let shown: MBSheetDetent = Self.detent(detent, priority: e.priority)
            if shown == .page { return .mbPage }
            if shown != .card { return .mbSheet }
        }
        return e.priority == .celebration ? .mbReward : .mbCard
    }

    static func detent(_ asked: MBSheetDetent, priority: MBPopupPriority) -> MBSheetDetent {
        priority == .confirm ? .card : asked
    }

    private static func registration(_ key: String) -> String {
        guard let bar = key.firstIndex(of: "|") else { return key }
        return String(key[key.index(after: bar)...])
    }

    private static func feel(for e: MBPopupEntry) {
        if case .drawer = e.draw { opens(); return }
        let k: String = registration(e.key)
        if k == "error" { MBHaptics.play(.refuse) }
        else if k.hasPrefix("alert-") { MBHaptics.play(.alarm) }
        else if k.hasPrefix("home-alert-") { MBHaptics.play(.cardLand) }
        else if k == "decision" || k.hasPrefix("decision-") || k.hasPrefix("home-decision-") || k.hasPrefix("review-") { MBHaptics.play(.cardLand) }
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

    @MainActor static func look(of e: MBPopupEntry) -> PlayerLook? {
        if e.phone != nil { return nil }
        return e.player ?? PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
    }

    @ViewBuilder private func entryView(_ e: MBPopupEntry) -> some View {
        Group {
            switch e.draw {
            case .drawer(let title, let detent, let bleed, let paper):
                MBSheet(title: title, detent: Self.detent(detent, priority: e.priority), bleed: bleed, paper: paper, onClose: e.onClose) { e.content() }
            case .raw:
                e.content().environment(\.popupClose, e.onClose).mbPopupCard()
            }
        }
        .environment(\.mbArea, e.area)
        .mbPlayerStyle(Self.look(of: e))
        .mbPhoneStyle(e.phone)
    }
}

final class MBPopupRegistrationRef {
    weak var host: MBPopupHost?
    var key: String?
}

struct MBPopupRegistration: UIViewRepresentable {
    let ref: MBPopupRegistrationRef

    final class Coordinator {
        let ref: MBPopupRegistrationRef
        init(ref: MBPopupRegistrationRef) { self.ref = ref }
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

private struct MBPopupHostModifier: ViewModifier {
    @Environment(\.mbPopupHost) private var parent
    @StateObject private var host = MBPopupHost()

    func body(content: Content) -> some View {
        content
            .overlay { MBPopupLayer(host: host) }
            .environment(\.mbPopupHost, host)
            .onAppear { host.attach(to: parent) }
            .onDisappear { host.detach() }
    }
}

struct MBPopupCarried: ViewModifier {
    var openHire: ((HireRequest) -> Void)?
    var phone: MBAppLook?

    func body(content: Content) -> some View {
        content
            .environment(\.openHire, openHire)
            .mbPhoneStyle(phone)
    }
}

struct MBPopupModifier<Card: View>: ViewModifier {
    @Environment(\.mbPopupHost) private var host
    @Environment(\.openHire) private var openHire
    @Environment(\.mbArea) private var area
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbSheetLook) private var sheetLook
    @Environment(\.mbPlaceLook) private var placeLook
    @State private var box = MBPopupBox()
    @State private var registered: String?
    @State private var uid = UUID().uuidString
    @State private var ref = MBPopupRegistrationRef()
    var key: String
    var priority: MBPopupPriority
    var active: Bool
    var draw: MBPopupDraw
    var onClose: () -> Void
    var onDismiss: (() -> Void)?
    var card: () -> Card

    init(key: String, priority: MBPopupPriority, active: Bool, draw: MBPopupDraw, onClose: @escaping () -> Void, onDismiss: (() -> Void)?, card: @escaping () -> Card) {
        self.key = key
        self.priority = priority
        self.active = active
        self.draw = draw
        self.onClose = onClose
        self.onDismiss = onDismiss
        self.card = card
    }

    func body(content view: Content) -> some View {
        let make: () -> Card = card
        let found: MBPopupLook? = MBPopupLook.resolve(palette: palette, sheet: sheetLook, place: placeLook)
        let phone: MBAppLook? = found?.phone
        let carried: MBPopupCarried = MBPopupCarried(openHire: openHire, phone: phone)
        let drawn: MBPopupDraw = draw
        let player: PlayerLook? = found?.player
        box.make = { AnyView(make().modifier(carried)) }
        box.close = onClose
        if registered != nil { box.queueRefresh() }
        return view
            .background(MBPopupRegistration(ref: ref))
            .onChange(of: MBPopupSignature(key: key, active: active, priority: priority, draw: drawn.signature, area: area, phone: phone, player: player), initial: true) { old, new in
                guard let host else { return }
                ref.host = host
                let full: String = uid + "|" + new.key
                if let r = registered, r != full || !new.active { host.remove(r); registered = nil; ref.key = nil }
                if new.active {
                    let begin = Perf.begin(.popupShow)
                    let closesSheet: Bool = !drawn.isCard
                    host.upsert(key: full, priority: new.priority, draw: drawn, area: new.area, phone: new.phone, player: new.player, content: { [box] in AnyView(MBPopupBoxView(box: box)) },
                                onClose: { [box, weak host] in
                                    box.close()
                                    if closesSheet { host?.remove(full) }
                                })
                    registered = full
                    ref.key = full
                    DispatchQueue.main.async { Perf.end(.popupShow, begin) }
                } else if old.active { onDismiss?() }
            }
    }
}

extension View {
    func mbPopupHost() -> some View { modifier(MBPopupHostModifier()) }

    func mbPopup<Content: View>(key: String, priority: MBPopupPriority, active: Bool, onClose: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(MBPopupModifier(key: key, priority: priority, active: active, draw: .raw, onClose: onClose, onDismiss: nil, card: content))
    }
}


enum MBPopupStep: Equatable {
    case popPage
    case closePopup

    static func forClose(pagesPushed: Int) -> MBPopupStep { pagesPushed > 0 ? .popPage : .closePopup }
}

struct MBPopupStack<Page: Hashable, Root: View, Destination: View>: View {
    @Environment(\.popupClose) private var closePopup
    @State private var path: [Page] = []
    @ViewBuilder var root: () -> Root
    @ViewBuilder var destination: (Page) -> Destination

    var body: some View {
        let pushed: Binding<[Page]> = $path
        let close: (() -> Void)? = closePopup
        let stepBack: () -> Void = {
            switch MBPopupStep.forClose(pagesPushed: pushed.wrappedValue.count) {
            case .popPage: pushed.wrappedValue.removeLast()
            case .closePopup: close?()
            }
        }
        return NavigationStack(path: pushed) {
            root()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Page.self) { (page: Page) in destination(page) }
        }
        .environment(\.popupClose, stepBack)
        .mbZoomScope()
    }
}
