import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

private enum SupplierSheet: Identifiable {
    case pick(String)

    var id: String {
        switch self {
        case .pick(let g): return "pick-" + g
        }
    }
}

struct CompanySuppliers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var sheet: SupplierSheet?
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if !store.levelOpen(.suppliers) {
                LevelLockCard(feature: .suppliers)
            } else {
                content
            }
        }
        .mbConfirm($pending)
    }

    @ViewBuilder private var content: some View {
        let rows: [SupplierGoodRow] = engine.supplierGoods(companyID: company.id)
        let cur: Currency = engine.currency(for: company)
        if rows.isEmpty {
            MBEmptyState(drawing: .emptySupply, title: "This business does not buy goods.")
                .mbCard()
                .accessibilityIdentifier("empty-supply")
        } else {
            let open: [SupplierGoodRow] = rows.filter { (r: SupplierGoodRow) -> Bool in !r.isCovered }
            let supplied: [SupplierGoodRow] = rows.filter { (r: SupplierGoodRow) -> Bool in r.isCovered }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                header(open.count)
                section("Needs a supplier", open, cur)
                section("Supplied", supplied, cur)
            }
            .mbSheet(item: $sheet, title: { (s: SupplierSheet) -> String in "Choose a supplier" }, detent: .full) { (s: SupplierSheet) in
                switch s {
                case .pick(let g):
                    SupplierPickSheet(companyID: company.id, goodID: g) { sheet = nil }
                }
            }
        }
    }

    private func header(_ open: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(open == 0 ? "Every good has a supplier." : open == 1 ? "One good has no supplier." : "\(open) goods have no supplier.")
                .mbText(.cardTitle)
            Text("Each good comes from one supplier you pick, at the price that supplier set. Businesses buying together get a group discount.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func section(_ title: String, _ rows: [SupplierGoodRow], _ cur: Currency) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(title).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                MBRowStack {
                    ForEach(rows) { (row: SupplierGoodRow) in goodRow(row, cur) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func goodRow(_ row: SupplierGoodRow, _ cur: Currency) -> some View {
        let hasOwn: Bool = row.contracts.contains { (c: SupplierContractRow) -> Bool in c.isOwn }
        let first: SupplierContractRow? = row.contracts.first
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button { sheet = .pick(row.good.rawValue) } label: {
                MBRow(title: row.name, subtitle: rowSubtitle(row, first), chevron: true, leading: {
                    SupplierGoodPicture(good: row.good, name: row.name)
                }, trailing: {
                    VStack(alignment: .trailing, spacing: MB.Space.xs) {
                        if let first {
                            Text(first.isOwn ? "At cost" : SupplierWords.perPack(first.priceAfterGroup, packUnits: row.packUnits, packName: row.packName, cur))
                                .mbText(.rowFigure, color: MB.inkBright)
                                .lineLimit(1)
                        }
                        MBStatusPill(text: row.isCovered ? "Supplied" : "No supplier", state: row.isCovered ? .ok : .bad)
                    }
                })
            }
            .buttonStyle(MBPressStyle())
            .accessibilityHint("Shows the suppliers for this good")
            .accessibilityIdentifier("suppliers-choose-\(row.good.rawValue)")
            ForEach(row.contracts) { (c: SupplierContractRow) in contractLine(c, row, cur) }
            if row.ownStock > 0 && !hasOwn {
                Button("Use my own") { useOwn(row) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .padding(.leading, MBRowMetrics.separatorInset)
                    .accessibilityIdentifier("suppliers-own-\(row.good.rawValue)")
            }
        }
        .padding(.bottom, MB.Space.s)
    }

    private func rowSubtitle(_ row: SupplierGoodRow, _ first: SupplierContractRow?) -> String {
        let use: String = "Uses about \(row.weeklyUnits) \(row.unitName) a week \u{00B7} \(row.onHand) in stock"
        guard let first else { return use }
        return (first.isOwn ? "Your own farms and factories" : first.sellerName) + " \u{00B7} " + use
    }

    private func contractLine(_ c: SupplierContractRow, _ row: SupplierGoodRow, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(contractNote(c))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if c.groupRate > 0 {
                    Text("Group discount \(Int((c.groupRate * 100).rounded())) percent").mbText(.caption, color: MB.gain)
                }
                Spacer(minLength: MB.Space.s)
                Button("End") { confirmEnd(c, row, cur) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("suppliers-end-\(c.id)")
            }
        }
        .padding(.leading, MBRowMetrics.separatorInset)
    }

    private func contractNote(_ c: SupplierContractRow) -> String {
        let cover: String = c.coverage >= 1 ? "Covers the whole weekly need" : "Covers \(Int((c.coverage * 100).rounded())) percent of the weekly need"
        if c.isOwn { return "Takes what your buildings hold \u{00B7} \(c.unitsPerWeek) a week \u{00B7} \(cover)" }
        return "\(c.unitsPerWeek) a week \u{00B7} \(cover) \u{00B7} paid when ordered"
    }

    private func useOwn(_ row: SupplierGoodRow) {
        let id: Int = company.id
        let good: GoodID = row.good
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Your own production now supplies this.", tone: "good") }
    }

    private func confirmEnd(_ c: SupplierContractRow, _ row: SupplierGoodRow, _ cur: Currency) {
        let id: Int = company.id
        let good: GoodID = row.good
        let seller: String? = c.sellerID
        pending = PendingAction(title: "End this supply?", message: "Nothing is charged. Pick a new supplier to keep this good stocked.", button: "End supply", destructive: true, amount: nil, currency: cur) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierEnd(companyID: id, good: good, sellerID: seller) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}

struct SupplierPickSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var goodID: String
    var onDone: () -> Void
    @State private var pending: PendingAction?

    var body: some View {
        let good = GoodID(rawValue: goodID)
        let offers: [SupplierOffer] = store.engine?.supplierOffers(companyID: companyID, good: good) ?? []
        let cur: Currency? = store.engine.flatMap { (e: GameEngine) -> Currency? in e.state.company(companyID).map { (c: Company) -> Currency in e.currency(for: c) } }
        let name: String = store.engine?.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }?.name ?? goodID
        let current: String? = store.engine.flatMap { (e: GameEngine) -> String? in SupplierBook.contracts(e.state, companyID: companyID, good: good).first?.key }
        Group {
            if let cur, !offers.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    ForEach(offers) { (o: SupplierOffer) in offerRow(o, good: good, name: name, cur: cur, isCurrent: o.sellerID == current) }
                }
            } else {
                MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
            }
        }
        .mbConfirm($pending)
    }

    private func offerRow(_ o: SupplierOffer, good: GoodID, name: String, cur: Currency, isCurrent: Bool) -> some View {
        let word = SupplierWords.priceWord(price: o.listedPrice, reference: o.referencePrice)
        return HStack(spacing: MB.Space.m) {
            if o.sellerKind == .government {
                MBIconView(.building, size: 28, color: MB.brass).frame(width: 48, height: 48)
            } else {
                MBPortrait(face: nil, name: o.sellerName, mood: nil, size: .m, label: o.sellerName, ring: .none)
            }
            SupplierGoodPicture(good: good, name: name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(o.sellerName).mbText(.name)
                Text(SupplierWords.perPack(o.priceAfterGroup, packUnits: o.packUnits, packName: o.packName, cur)).mbText(.rowFigure, color: MB.inkBright)
                Text(SupplierWords.coverage(o)).mbText(.caption, color: o.isFull ? MB.inkFaint : MB.inkSoft)
                MBStatusPill(text: o.isFull ? "Full" : word.text, state: o.isFull ? .closed : word.state)
            }
            Spacer(minLength: MB.Space.s)
            Button(isCurrent ? "Chosen" : "Choose") { choose(o) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .fixedSize()
                .disabled(o.isFull || isCurrent)
                .accessibilityIdentifier("supplier-choose-\(o.sellerID)")
        }
        .opacity(o.isFull ? 0.5 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("supplier-offer-\(o.sellerID)")
    }

    private func choose(_ o: SupplierOffer) {
        if o.coverage < 1 {
            pending = PendingAction(title: "\(o.sellerName) covers part of the need", message: "It can supply \(Int((o.coverage * 100).rounded())) percent of the weekly need. The rest of the need is not covered by this seller.",
                                    button: "Choose", destructive: false, alwaysAsk: true) { sign(o) }
        } else {
            sign(o)
        }
    }

    private func sign(_ o: SupplierOffer) {
        let id: Int = companyID
        let good = GoodID(rawValue: goodID)
        let seller: String = o.sellerID
        let result: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in e.supplierChoose(companyID: id, good: good, sellerID: seller) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("\(o.sellerName) is now your supplier.", tone: "good"); onDone() }
    }
}
