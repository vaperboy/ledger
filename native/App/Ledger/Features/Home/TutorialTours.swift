import SwiftUI
import Businesses
import Simulation

enum FirstRunFlags {
    static func appHelp(_ appID: String) -> String { "firstRun.appHelp." + appID }
    static func tourFlag(_ id: String) -> String { "firstRun.tour." + id }
    static let skipTutorial = "firstRun.skipTutorial"

    static func seen(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func mark(_ key: String) { UserDefaults.standard.set(true, forKey: key) }
    static func clear(_ key: String) { UserDefaults.standard.removeObject(forKey: key) }
}

struct CoachAnchorKey: PreferenceKey {
    static let defaultValue: [CoachStop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [CoachStop: Anchor<CGRect>], nextValue: () -> [CoachStop: Anchor<CGRect>]) {
        value.merge(nextValue()) { (_: Anchor<CGRect>, new: Anchor<CGRect>) -> Anchor<CGRect> in new }
    }
}

@MainActor
@Observable
final class CoachFocus {
    static let shared = CoachFocus()

    private(set) var stop: CoachStop?
    private(set) var ticket: Int = 0
    var guiding: Bool = false
    var showing: Bool = false
    var bubbleHeight: CGFloat = 0
    var dock: CGRect?
    @ObservationIgnored var dockOwner: UUID?

    func move(to next: CoachStop) {
        stop = next
        ticket &+= 1
    }
}

struct CoachDock: View {
    @Environment(\.mbTabActive) private var tabActive
    @State private var id = UUID()
    @State private var frame = CGRect.zero

    private var open: Bool { CoachFocus.shared.showing && CoachFocus.shared.guiding }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: open ? CoachFocus.shared.bubbleHeight + MB.Space.s : 0)
            .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (now: CGRect) in
                frame = now
                claim()
            }
            .onAppear { claim() }
            .onChange(of: tabActive) { _, _ in claim() }
            .onDisappear { release() }
            .accessibilityHidden(true)
    }

    private func claim() {
        guard tabActive else {
            release()
            return
        }
        CoachFocus.shared.dockOwner = id
        CoachFocus.shared.dock = frame
    }

    private func release() {
        guard CoachFocus.shared.dockOwner == id else { return }
        CoachFocus.shared.dockOwner = nil
        CoachFocus.shared.dock = nil
    }
}

private struct CoachAnchorModifier: ViewModifier {
    let stop: CoachStop
    let enabled: Bool
    @State private var live = false
    @AccessibilityFocusState private var focused: Bool

    func body(content: Content) -> some View {
        let on: Bool = enabled && live
        return content
            .accessibilityFocused($focused)
            .transformAnchorPreference(key: CoachAnchorKey.self, value: .bounds) { (value: inout [CoachStop: Anchor<CGRect>], a: Anchor<CGRect>) in
                if on { value[stop] = a }
            }
            .onAppear { live = true }
            .onDisappear { live = false }
            .onChange(of: CoachFocus.shared.ticket) { _, _ in
                if enabled && live && CoachFocus.shared.stop == stop { focused = true }
            }
    }
}

extension View {
    func coachAnchor(_ stop: CoachStop, enabled: Bool = true) -> some View {
        modifier(CoachAnchorModifier(stop: stop, enabled: enabled))
    }
}

enum CoachTrigger: Equatable {
    case tab(AppTab)
    case app(PhoneApp)
    case anywhere
}

struct CoachTour {
    var id: String
    var feature: LevelFeature
    var trigger: CoachTrigger
    var marks: [CoachMark]
    var delay: Double = 0.6

    var key: String { FirstRunFlags.tourFlag(id) }
}

@MainActor
enum CoachPacing {
    static let gap: TimeInterval = 60
    private static var last: Date?

    static var allows: Bool {
        guard let last, !TestHooks.shared.coachUnpaced else { return true }
        return Date().timeIntervalSince(last) >= gap
    }

    static func record() { last = Date() }
}

enum CoachTours {
    private static let destinations: [(feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)] = [
        (.phone, .tab(.phone), .tabItem(AppTab.phone.rawValue), nil),
        (.store, .tab(.custom), .customTab, .tabBar),
        (.newCompany, .tab(.group), .tabItem(AppTab.group.rawValue), nil),
        (.rankings, .app(.rankings), .appHeader, nil),
        (.insurance, .app(.atlas), .appHeader, nil),
        (.auctions, .app(.marketplace), .appHeader, nil),
        (.marketplace, .app(.marketplace), .appHeader, nil),
        (.invest, .app(.market), .appHeader, nil),
        (.luxury, .app(.luxury), .appHeader, nil),
    ]

    static func covers(_ target: String) -> Bool {
        destinations.contains { (d: (feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)) -> Bool in d.feature.rawValue == target }
    }

    static let all: [CoachTour] = destinations.map { (d: (feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)) -> CoachTour in
        CoachTour(id: "hint." + d.feature.rawValue, feature: d.feature, trigger: d.trigger,
                  marks: [CoachMark(stop: d.stop, text: FeatureUnlocks.row(d.feature).hint, fallback: d.fallback)], delay: 0.9)
    }
}

extension GameStore {
    func showsApp(_ app: PhoneApp) -> Bool {
        if case .appTab(let t)? = path(for: tab).last, t.app == app { return true }
        return path(for: tab).last == .app(app)
    }
}

enum TutorialTours {
    private static var allSeen = false

    static var anyUnseen: Bool {
        if allSeen { return false }
        let unseen: Bool = CoachTours.all.contains { (t: CoachTour) -> Bool in !FirstRunFlags.seen(t.key) }
        if !unseen { allSeen = true }
        return unseen
    }
}
