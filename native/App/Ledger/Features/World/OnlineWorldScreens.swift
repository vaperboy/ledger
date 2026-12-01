import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

extension GameStore {
    /// Online the country's tax rates are the server's; the local government mirrors them so every screen and tax in the game agrees.
    func adoptServerRates(_ c: ServerCountry) {
        guard let e = engine, let g = GovernmentBridge.world(e.state).government,
              g.policy.transferTax != c.transferTax || g.policy.gainsTax != c.gainsTax else { return }
        act { (eng: inout GameEngine) -> Void in
            eng.update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
                GovernmentBridge.adoptRates(&s, transferTax: c.transferTax, gainsTax: c.gainsTax)
            }
        }
    }
}

enum ServerWorldWords {
    static func when(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }

    static func left(_ d: Date) -> String {
        let secs: TimeInterval = d.timeIntervalSinceNow
        if secs <= 0 { return "a moment" }
        let days: Int = Int(secs / 86_400)
        let hours: Int = Int(secs / 3_600)
        if days >= 1 { return days == 1 ? "1 day" : "\(days) days" }
        if hours >= 1 { return hours == 1 ? "1 hour" : "\(hours) hours" }
        return "under an hour"
    }

    static func promise(_ p: ServerElection.Promise) -> String {
        switch p.kind {
        case "transferTax": return "Transfer tax to \(CivicWords.pct1(p.value))"
        case "gainsTax": return "Gains tax to \(CivicWords.pct1(p.value))"
        default: return p.kind
        }
    }

    static func initials(_ name: String) -> String {
        let parts: [Substring] = name.split(separator: " ")
        let s: String = parts.prefix(2).compactMap { (p: Substring) -> String? in p.first.map { String($0) } }.joined()
        return s.isEmpty ? "?" : s.uppercased()
    }
}

struct ServerWorldGate<Content: View>: View {
    @ObservedObject private var world = ServerWorldStore.shared
    @Environment(GameStore.self) var store
    var content: (ServerElection) -> Content

    init(@ViewBuilder content: @escaping (ServerElection) -> Content) {
        self.content = content
    }

    var body: some View {
        if let s = world.state {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let note = world.staleNote {
                    MBStatusPill(text: "Not up to date", state: .tight)
                    Text(note).mbText(.caption, color: MB.inkSoft)
                }
                content(s)
            }
        } else if case .failed(let why) = world.phase {
            MBEmptyState(drawing: .error, title: "The shared world did not open. " + why, actionTitle: "Try again",
                         action: { Task { @MainActor in await world.refresh(store: store, force: true) } })
                .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            VStack(spacing: MB.Space.gutter) {
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
            }
        }
    }
}
