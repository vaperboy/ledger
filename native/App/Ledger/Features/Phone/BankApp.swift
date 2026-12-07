import SwiftUI
import GameCore
import Countries
import Simulation

enum BankTab: String, CaseIterable, Hashable {
    case account = "Account", loans = "Loans", statements = "Statements"
}

struct BankRequest: Equatable {
    var account: BankAccountID
    var tab: BankTab = .account
    var applyLoan: Double? = nil
}

@MainActor
struct BankFmt {
    var store: GameStore
    var company: Company?
    func short(_ v: Double) -> String { company.map { store.short(v, in: $0) } ?? store.short(v) }
    func full(_ v: Double) -> String { company.map { store.money(v, in: $0) } ?? store.money(v) }
    func currency(_ e: GameEngine) -> Currency { company.map { e.currency(for: $0) } ?? e.homeCurrency }
}

enum BankGlyph {
    static let transfer = "M4 8 H19 M15 4 L19 8 L15 12 M20 16 H5 M9 12 L5 16 L9 20"
    static let bill = "M6 3 H18 V21 L15 19 L12 21 L9 19 L6 21 Z M9 8 H15 M9 12 H15"
}

struct BankApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbTrail) private var parentTrail
    @Environment(\.mbPhoneHome) private var phoneHome
    @State private var account: BankAccountID?
    @State private var tab: BankTab = .account

    var body: some View {
        BankChooser { (id: BankAccountID) in
            tab = .account
            account = id
        }
        .accessibilityIdentifier("bank-app")
        .mbScreen(title: "Bank", accent: PhoneApp.bank.mbAccent, showsBack: true)
        .navigationDestination(item: $account) { (id: BankAccountID) in
            BankAccountScreen(account: id, tab: $tab)
                .id(id)
                .environment(\.mbTrail, parentTrail + ["Bank"])
                .environment(\.mbPhoneHome, phoneHome)
        }
        .onAppear { take() }
        .onChange(of: store.appRequest) { _, _ in take() }
    }

    private func take() {
        guard let r = store.takeBankRequest() else { return }
        if let amount = r.applyLoan { store.pendingLoanApply = amount }
        tab = r.tab
        account = r.account
    }
}

struct BankChooser: View {
    @Environment(GameStore.self) var store
    var open: (BankAccountID) -> Void

    var body: some View {
        Group {
            if let s = store.summary("bank.chooser", { (e: GameEngine) -> BankChooserSummary in BankChooserSummary.make(e) }) {
                MBScroll {
                    ForEach(s.rows.filter { (r: BankChooserRow) -> Bool in r.isPersonal }) { (r: BankChooserRow) in row(r) }
                    if s.rows.contains(where: { (r: BankChooserRow) -> Bool in !r.isPersonal }) {
                        Text("Companies").mbText(.caption, color: MB.inkFaint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(s.rows.filter { (r: BankChooserRow) -> Bool in !r.isPersonal }) { (r: BankChooserRow) in row(r) }
                    }
                }
            } else {
                Color.clear
            }
        }
        .accessibilityIdentifier("bank-chooser")
    }

    private func row(_ r: BankChooserRow) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(r.id)
        } label: {
            MBRow(title: r.name, subtitle: r.subtitle, chevron: true, leading: {
                MBIconView(r.isPersonal ? .person : .home, size: 18, color: MB.brass)
                    .frame(width: 36, height: 36)
                    .mbWell()
                    .clipShape(Circle())
            }, trailing: {
                MBMoney(amount: r.figure, currency: r.currency, role: .rowFigure, kind: r.isPersonal ? .amount : .change)
            })
        }
        .buttonStyle(MBPressStyle())
        .mbCard()
        .accessibilityIdentifier("bank-pick-\(r.id.id)")
    }
}

extension BankFmt {
    func signed(_ v: Double) -> String { (v >= 0 ? "+" : "\u{2212}") + short(abs(v)) }
}
