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

struct TxField: Equatable, Sendable {
    let label: String
    let value: String
}

struct TxLinkSummary: Equatable, Sendable {
    let title: String
    let subtitle: String
    let icon: MBIcon
}

struct TransactionDetailSummary: ScreenSummary {
    let companyName: String
    let currency: Currency
    let found: Bool
    let label: String
    let categoryText: String
    let amount: Double
    let icon: MBIcon
    let fields: [TxField]
    let account: String
    let note: String
    let link: TxLinkSummary?

    static func make(_ e: GameEngine, companyID: Int, transactionID: String) -> TransactionDetailSummary {
        guard let co = e.state.company(companyID) else {
            return TransactionDetailSummary(companyName: "", currency: e.homeCurrency, found: false, label: "", categoryText: "",
                                            amount: 0, icon: .coin, fields: [], account: "", note: "", link: nil)
        }
        let currency: Currency = e.currency(for: co)
        guard let d = e.transactionDetail(companyID: co.id, id: transactionID) else {
            return TransactionDetailSummary(companyName: co.name, currency: currency, found: false, label: "", categoryText: "",
                                            amount: 0, icon: .coin, fields: [], account: "", note: "", link: nil)
        }
        let t: LedgerTransaction = d.transaction
        var link: TxLinkSummary? = nil
        if let l = t.link {
            let subtitle: String = l.kind == "loan" ? "Loan" : (l.kind == "supplier" ? "Supplier record, under the company's Finances" : (l.kind == "payroll" ? "Payroll" : "Linked record"))
            let icon: MBIcon = l.kind == "loan" ? .bank : (l.kind == "supplier" ? .till : (l.kind == "payroll" ? .team : .document))
            link = TxLinkSummary(title: l.title, subtitle: subtitle, icon: icon)
        }
        return TransactionDetailSummary(companyName: co.name, currency: currency, found: true, label: t.label,
                                        categoryText: t.category + " \u{00B7} " + t.dateText, amount: t.amount,
                                        icon: BankTxGlyphs.icon(t.categoryID, inflow: t.amount >= 0),
                                        fields: d.fields.map { TxField(label: $0.0, value: $0.1) }, account: d.account,
                                        note: t.note ?? "", link: link)
    }
}

struct BankTransactionDetailScreen: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var transactionID: String
    @State private var note: String = ""
    @State private var noted: Bool = false

    init(companyID: Int, transactionID: String) {
        self.companyID = companyID
        self.transactionID = transactionID
    }

    var body: some View {
        let s = store.summary("bank.tx.\(companyID).\(transactionID)") {
            TransactionDetailSummary.make($0, companyID: companyID, transactionID: transactionID)
        }
        MBScroll {
            if let s {
                if s.found {
                    header(s)
                    fields(s)
                    noteBlock(s)
                    linkBlock(s)
                } else {
                    MBEmptyState.nothingFound(
                                 title: "This transaction is no longer in the ledger. Older rows are folded together as the ledger grows.",
                                 action: nil)
                }
            }
        }
        .mbScreen(title: "Transaction", subtitle: s?.companyName ?? "", accent: MBAccent.brass, showsBack: true)
        .onChange(of: s?.note, initial: true) { _, new in
            if !noted, let new { note = new; noted = true }
        }
    }

    private func header(_ s: TransactionDetailSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(s.icon, size: MB.Icon.m, color: MB.brass)
                .frame(width: 44, height: 44)
                .mbWell(radius: 22)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(s.label).mbText(.name).lineLimit(2)
                Text(s.categoryText).mbText(.caption)
            }
            Spacer(minLength: MB.Space.s)
            MBMoney(amount: s.amount, currency: s.currency, role: .cardFigure, kind: .change, countsUp: true)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func fields(_ s: TransactionDetailSummary) -> some View {
        VStack(spacing: 0) {
            ForEach(s.fields, id: \.label) { f in
                MBRow(title: f.label) { Text(f.value).mbText(.rowFigure) }
                MBHairline()
            }
            MBRow(title: "Account") { Text(s.account).mbText(.rowFigure) }
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: .infinity)
        .mbCard(lift: .flat)
    }

    private func noteBlock(_ s: TransactionDetailSummary) -> some View {
        let dirty: Bool = note != s.note
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Note").mbText(.caption)
            MBField(text: $note, isAmount: false)
                .accessibilityIdentifier("bank-tx-note")
            HStack(spacing: MB.Space.s) {
                if dirty { MBNewDot() }
                Button("Save note") { save() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(!dirty)
                    .accessibilityIdentifier("bank-tx-save-note")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save() {
        let text: String = note
        let id: String = transactionID
        let company: Int = companyID
        let ok: Bool = store.act({ (e: inout GameEngine) -> Bool in e.setTransactionNote(companyID: company, id: id, note: text) }) ?? false
        if ok {
            store.show(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Note removed." : "Note saved.", tone: "good")
        } else {
            store.show("The note could not be saved.", tone: "warn")
        }
    }

    @ViewBuilder private func linkBlock(_ s: TransactionDetailSummary) -> some View {
        if let l = s.link {
            MBRow(title: l.title, subtitle: l.subtitle) {
                MBIconView(l.icon, size: MB.Icon.m, color: MB.inkSoft)
            }
            .padding(.horizontal, MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard()
            .accessibilityIdentifier("bank-tx-link")
        }
    }
}
