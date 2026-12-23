import SwiftUI
import GameCore
import Countries
import Simulation

enum BankTxGlyphs {
    static func category(_ id: String) -> String {
        switch id {
        case "sales": return MBGlyph.arrowIn
        case "purchases": return BankGlyph.bill
        case "payroll": return MBGlyph.people
        case "rent": return MBGlyph.home
        case "marketing": return MBGlyph.market
        case "insurance": return MBGlyph.lock
        case "running": return MBGlyph.settings
        case "interest", "loans": return BankGlyph.transfer
        case "tax": return MBGlyph.reports
        case "accounting": return MBGlyph.accounting
        case "fines": return MBGlyph.warning
        case "equipment": return MBGlyph.projects
        case "owner": return MBGlyph.person
        default: return MBGlyph.list
        }
    }

    static func icon(_ id: String, inflow: Bool) -> MBIcon {
        switch id {
        case "sales": return .coinIn
        case "purchases": return .till
        case "payroll": return .team
        case "rent", "bills": return .home
        case "marketing": return .chartUp
        case "insurance": return .shield
        case "running": return .settings
        case "interest", "loans": return .bank
        case "tax", "accounting": return .document
        case "fines": return .gavel
        case "equipment": return .wrench
        case "owner": return .person
        default: return inflow ? .coinIn : .till
        }
    }
}

struct BankTransactionDetailSummary: ScreenSummary {
    let found: Bool
    let label: String
    let dateText: String
    let amount: Double
    let icon: MBIcon
    let who: String
    let why: String
    let balanceAfter: Double
    let currency: Currency

    static func make(_ e: GameEngine, transactionID: String) -> BankTransactionDetailSummary {
        guard let d = e.bankTransactionDetail(id: transactionID) else {
            return BankTransactionDetailSummary(found: false, label: "", dateText: "", amount: 0, icon: .coin, who: "", why: "", balanceAfter: 0, currency: e.homeCurrency)
        }
        let t: BankTransaction = d.transaction
        return BankTransactionDetailSummary(found: true, label: t.label, dateText: t.dateText, amount: t.amount,
                                            icon: BankTxGlyphs.icon(t.category, inflow: t.amount >= 0), who: d.who, why: d.why,
                                            balanceAfter: d.balanceAfter, currency: e.homeCurrency)
    }
}

struct BankTransactionDetailScreen: View {
    @Environment(GameStore.self) var store
    var transactionID: String

    var body: some View {
        let s = store.summary("bank.tx.\(transactionID)") { BankTransactionDetailSummary.make($0, transactionID: transactionID) }
        BankPage(active: true) {
            if let s, s.found { header(s) }
        } sheet: {
            if let s {
                if s.found {
                    fields(s)
                } else {
                    MBEmptyState.nothingFound(title: "This movement is no longer on your statement.", action: nil)
                }
            }
        }
        .mbScreen(title: "Movement", showsBack: true)
    }

    private func fields(_ s: BankTransactionDetailSummary) -> some View {
        VStack(spacing: 0) {
            MBRow(title: "What", subtitle: s.label)
            MBHairline()
            MBRow(title: "Who", subtitle: s.who)
            MBHairline()
            MBRow(title: "Why", subtitle: s.why)
            MBHairline()
            MBRow(title: "Date", subtitle: s.dateText)
            MBHairline()
            MBRow(title: "Balance after") { MBMoney(amount: s.balanceAfter, currency: s.currency, role: .rowFigure, kind: .amount) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("bank-tx-fields")
    }

    @ViewBuilder private func header(_ s: BankTransactionDetailSummary) -> some View {
        MBIconWell(icon: s.icon)
        Text(s.label).mbText(.name).fixedSize(horizontal: false, vertical: true)
        MBMoney(amount: s.amount, currency: s.currency, role: .dashFigure, kind: .change, countsUp: true)
    }
}
