import SwiftUI
import GameCore
import Countries
import Simulation

struct SupplierRecordsSummary: ScreenSummary {
    struct Line: Equatable, Identifiable {
        var id: String
        var name: String
        var detail: String
        var value: String
        var note: String
        var current: Bool
    }

    var lines: [Line]
    var total: Int
    var matches: Int

    @MainActor static func build(_ e: GameEngine, _ co: Company, store: GameStore, search: String) -> SupplierRecordsSummary {
        let all: [SupplierRecord] = e.supplierRecords(companyID: co.id) ?? []
        let query: String = search.trimmingCharacters(in: .whitespaces).lowercased()
        let records: [SupplierRecord] = query.isEmpty ? all : all.filter { (s: SupplierRecord) -> Bool in
            s.name.lowercased().contains(query) || s.owner.lowercased().contains(query)
        }
        let fmt = BankFmt(store: store, company: co)
        let lines: [Line] = records.map { (s: SupplierRecord) -> Line in
            var sub: String = s.relationship
            if s.discount > 0.0001 { sub += " \u{00B7} " + NumberStyle.home.percent(s.discount, decimals: 0) + " discount" }
            if s.isCurrentGoodsSupplier { sub += " \u{00B7} goods" }
            if s.isCurrentRepairSupplier { sub += " \u{00B7} repairs" }
            let open: Bool = s.openInvoices > 0.5
            return Line(id: s.id, name: s.name, detail: sub, value: open ? fmt.short(s.openInvoices) : "",
                        note: open ? "open bills" : (s.purchasesTotal > 0.5 ? fmt.short(s.purchasesTotal) + " bought" : ""),
                        current: s.isCurrentGoodsSupplier || s.isCurrentRepairSupplier)
        }
        return SupplierRecordsSummary(lines: lines, total: all.count, matches: records.count)
    }
}

struct CompanySupplierRecords: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var search: String = ""
    @State private var showAll: Bool = false

    private static let collapsed: Int = 5

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let week: Int = e.state.week
            let s: SupplierRecordsSummary? = store.summary("supplier.records.\(co.id).\(week).\(search)") { (g: GameEngine) -> SupplierRecordsSummary in
                SupplierRecordsSummary.build(g, co, store: store, search: search)
            }
            if let s, s.total > 0 {
                let shown: [SupplierRecordsSummary.Line] = showAll || !search.isEmpty ? s.lines : Array(s.lines.prefix(Self.collapsed))
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Supplier records").mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    if s.total > Self.collapsed || !search.isEmpty {
                        MBField(text: $search, placeholder: "Search suppliers").accessibilityIdentifier("supplier-record-search")
                    }
                    if shown.isEmpty {
                        Text("No supplier matches.").mbText(.caption, color: MB.inkFaint)
                    }
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { (n: Int, l: SupplierRecordsSummary.Line) in
                            if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                            NavigationLink {
                                CompanySupplierRecordPage(companyID: co.id, supplierID: l.id)
                            } label: {
                                SupplierRow(name: l.name, detail: l.detail, value: l.value, valueNote: l.note, current: l.current, identifier: "supplier-record-row")
                            }
                            .buttonStyle(MBPressStyle())
                            .mbStagger(showAll && n >= Self.collapsed ? n - Self.collapsed : 0)
                        }
                    }
                    if search.isEmpty && s.lines.count > Self.collapsed {
                        Button(showAll ? "Show fewer" : "Show all \(s.lines.count)") {
                            withAnimation(MBMotion.enter) { showAll.toggle() }
                        }
                        .buttonStyle(MBQuietButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
        }
    }
}

struct CompanySupplierRecordPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var supplierID: String

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let fmt = BankFmt(store: store, company: co)
            Group {
                if let s = (e.supplierRecords(companyID: co.id) ?? []).first(where: { $0.id == supplierID }) {
                    MBScroll {
                        header(s)
                        terms(s, fmt)
                        purchases(s, co, fmt)
                    }
                } else {
                    MBEmptyState.nothingFound(title: "This supplier is no longer on record.", action: nil)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .mbScreen(title: (e.supplierRecords(companyID: co.id) ?? []).first(where: { $0.id == supplierID })?.name ?? "Supplier", subtitle: "Supplier record", showsBack: true)
        }
    }

    private func header(_ s: SupplierRecord) -> some View {
        MBRow(title: s.name, subtitle: s.owner.isEmpty ? s.relationship : s.owner + " \u{00B7} " + s.relationship, leading: {
            ZStack {
                Circle().fill(MB.well).overlay(Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.hair))
                Text(initials(s.name)).mbText(.name, color: MB.brass)
            }
            .frame(width: 36, height: 36)
        })
        .mbCard()
    }

    private func initials(_ name: String) -> String {
        let letters: [String] = name.split(separator: " ").prefix(2).compactMap { (w: Substring) -> String? in w.first.map { String($0).uppercased() } }
        return letters.joined()
    }

    private func terms(_ s: SupplierRecord, _ fmt: BankFmt) -> some View {
        var roles: [String] = []
        if s.isCurrentGoodsSupplier { roles.append("Supplies your goods") }
        if s.isCurrentRepairSupplier { roles.append("Services your equipment") }
        let role: String = roles.isEmpty ? "No standing arrangement" : roles.joined(separator: ", ")
        let discount: String = s.discount > 0.0001 ? NumberStyle.home.percent(s.discount, decimals: 1) : "None"
        return VStack(alignment: .leading, spacing: 0) {
            Text("Agreement and terms").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            SupplierFact(label: "Arrangement", value: role)
            SupplierFact(label: "Agreement", value: s.agreement ?? "No written agreement")
            SupplierFact(label: "Discount", value: discount)
            SupplierFact(label: "Rating", value: NumberStyle.home.number(s.rating, decimals: 1))
            SupplierFact(label: "Bought in total", value: fmt.full(s.purchasesTotal))
            SupplierFact(label: "Open bills", value: fmt.full(s.openInvoices), tint: s.openInvoices > 0.5 ? MB.caution : nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func purchases(_ s: SupplierRecord, _ co: Company, _ fmt: BankFmt) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Purchases and deliveries").mbText(.cardTitle, color: MB.ink)
            if s.recentPurchases.isEmpty {
                Text("No purchases booked yet. Each delivery you pay for is booked in the ledger and listed here.").mbText(.caption, color: MB.inkSoft)
            } else {
                let balances: [String: String] = Self.runningBalances(s.recentPurchases, fmt)
                LazyVStack(spacing: 0) {
                    ForEach(Array(s.recentPurchases.enumerated()), id: \.element.id) { (n: Int, t: LedgerTransaction) in
                        if n > 0 { MBHairline().padding(.leading, MB.Space.xs) }
                        NavigationLink {
                            BankTransactionDetailScreen(companyID: co.id, transactionID: t.id)
                        } label: {
                            MBRow(title: t.label, subtitle: [t.category, t.dateText, balances[t.id] ?? ""].filter { (x: String) -> Bool in !x.isEmpty }.joined(separator: " \u{00B7} "), trailing: {
                                HStack(spacing: MB.Space.s) {
                                    Text(fmt.signed(t.amount)).mbText(.rowFigure, color: MB.ink)
                                    MBSeal(text: "Paid", feel: nil, cue: nil)
                                }
                            })
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("supplier-record-purchase")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private static func runningBalances(_ list: [LedgerTransaction], _ fmt: BankFmt) -> [String: String] {
        var total: Double = 0
        var out: [String: String] = [:]
        for t in list.reversed() {
            total += abs(t.amount)
            out[t.id] = "total " + fmt.short(total)
        }
        return out
    }
}

struct SupplierRow: View {
    var name: String
    var detail: String
    var value: String = ""
    var valueTint: Color? = nil
    var valueNote: String = ""
    var current: Bool = false
    var identifier: String = ""

    var body: some View {
        MBRow(title: name, subtitle: detail, leading: {
            ZStack {
                Circle().fill(MB.well).overlay(Circle().strokeBorder(current ? MB.brass : MB.hair, lineWidth: MB.Stroke.hair))
                MBIconView(current ? .check : .cart, size: MB.Icon.s, color: current ? MB.brass : MB.inkFaint)
            }
            .frame(width: 36, height: 36)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                if !value.isEmpty { Text(value).mbText(.rowFigure, color: valueTint ?? MB.caution) }
                if !valueNote.isEmpty { Text(valueNote).mbText(.caption, color: MB.inkFaint) }
                if current { MBStatusPill(text: "In use", state: .live) }
            }
        })
        .mbIdentifier(identifier)
    }
}
