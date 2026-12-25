import SwiftUI
import Simulation

enum LedgerLinks {
    static let terms: URL = URL(string: "https://ledger.vitoma.no/terms.html") ?? URL(fileURLWithPath: "/")
    static let privacy: URL = URL(string: "https://ledger.vitoma.no/privacy.html") ?? URL(fileURLWithPath: "/")
    static let support: URL = URL(string: "https://ledger.vitoma.no/support.html") ?? URL(fileURLWithPath: "/")
}

struct StarterOffer: ViewModifier {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @State private var armed = false
    @State private var armedAt: Int?
    private static let shownKey = "ledger.starterOfferShown"

    private var m7Done: Bool {
        guard let e = store.engine else { return false }
        return PlayerGoals.ladder(e.state)?.first(where: { (g: PlayerGoals.LadderGoal) -> Bool in g.id == "M7" })?.done ?? false
    }

    private var shownBefore: Bool { UserDefaults.standard.bool(forKey: Self.shownKey) }

    private var neverPaid: Bool {
        let state: StoreState = StoreSession.shared.state
        return !ent.hasStorePurchase && state.paid != true && state.starterPackBought != true
    }

    private var today: Int { store.engine.map { $0.state.week * 7 + $0.state.day } ?? 0 }

    private var ready: Bool {
        armed && today > (armedAt ?? Int.max) && !store.holdsHomeFigures && !store.popupOpen && store.events.stage == nil
            && purchases.page == nil && purchases.price(.starterPack) != nil
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: m7Done) { old, now in if now && !old && !shownBefore && neverPaid { armed = true; armedAt = today } }
            .onChange(of: ready) { _, now in if now { show() } }
    }

    private func show() {
        armed = false
        guard !shownBefore, neverPaid else { return }
        UserDefaults.standard.set(true, forKey: Self.shownKey)
        purchases.page = .item(.starterPack)
    }
}
