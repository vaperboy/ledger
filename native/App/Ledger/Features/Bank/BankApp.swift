import SwiftUI
import GameCore
import Countries
import Simulation

enum BankTab: String, CaseIterable, Hashable {
    case account = "Account", loans = "Loans", tax = "Tax", statements = "Statements"
}

struct BankRequest: Equatable {
    var tab: BankTab = .account
    var applyLoan: Double? = nil
}

@MainActor
struct BankFmt {
    var store: GameStore
    var company: Company?
    func short(_ v: Double) -> String { company.map { store.compact(v, in: $0) } ?? store.compact(v) }
    func full(_ v: Double) -> String { company.map { store.amount(v, in: $0) } ?? store.amount(v) }
    func currency(_ e: GameEngine) -> Currency { company.map { e.currency(for: $0) } ?? e.homeCurrency }
}

enum BankGlyph {
    static let transfer = "M4 8 H19 M15 4 L19 8 L15 12 M20 16 H5 M9 12 L5 16 L9 20"
    static let bill = "M6 3 H18 V21 L15 19 L12 21 L9 19 L6 21 Z M9 8 H15 M9 12 H15"
}

struct BankApp: View {
    @Environment(GameStore.self) var store
    @DayKept("bank") private var tab: BankTab = .account
    @State private var linked: BankTab?
    @State private var shown = false

    static func backGoesToAccount(_ tab: BankTab, linked: BankTab?) -> Bool { tab != .account && tab != linked }

    static func showsAccountChip(_ tab: BankTab, linked: BankTab?) -> Bool { tab != .account && !backGoesToAccount(tab, linked: linked) }

    static func linkedTab(_ requested: BankTab, alreadyShown: Bool) -> BankTab? { alreadyShown ? nil : requested }

    var body: some View {
        BankAccountScreen(tab: $tab, linked: $linked)
            .onAppear {
                take()
                shown = true
            }
            .onChange(of: store.appRequest) { _, _ in take() }
    }

    private func take() {
        guard let r = store.takeBankRequest() else { return }
        if let amount = r.applyLoan { store.pendingLoanApply = amount }
        linked = Self.linkedTab(r.tab, alreadyShown: shown)
        tab = r.tab
    }
}

extension BankFmt {
    func signed(_ v: Double) -> String { (v >= 0 ? "+" : "\u{2212}") + short(abs(v)) }
}
