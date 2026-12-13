import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

private enum SupplierSheet: Identifiable {
    case pick(String)
    case order(String)

    var id: String {
        switch self {
        case .pick(let g): return "pick-" + g
        case .order(let g): return "order-" + g
        }
    }

    var title: String {
        switch self {
        case .pick: return "Choose a supplier"
        case .order: return "Order once"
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
            MBEmptyState.nothingYet(title: "This business does not buy goods.")
        } else {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                header(rows)
                ForEach(rows) { (row: SupplierGoodRow) in goodCard(row, cur) }
            }
            .mbSheet(item: $sheet, title: { (s: SupplierSheet) -> String in s.title }, detent: .full) { (s: SupplierSheet) in
                switch s {
                case .pick(let g):
                    SupplierPickSheet(companyID: company.id, goodID: g) { (seller: String) in
                        sheet = nil
                        store.push(.supplierTalk(company.id, g, seller))
                    }
                case .order(let g):
                    SupplierOrderSheet(companyID: company.id, goodID: g) { sheet = nil }
                }
            }
        }
    }

    private func header(_ rows: [SupplierGoodRow]) -> some View {
        let open: Int = rows.filter { (r: SupplierGoodRow) -> Bool in !r.isCovered }.count
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(open == 0 ? "Every good has a supplier." : open == 1 ? "One good has no supplier." : "\(open) goods have no supplier.")
                .mbText(.cardTitle)
            Text("Goods only arrive from a supplier you have picked. Chains and groups of businesses buy cheaper together.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if open > 0 {
                Button("Pick the cheapest for all") { pickCheapest() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("suppliers-pick-cheapest")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
    }

    private func goodCard(_ row: SupplierGoodRow, _ cur: Currency) -> some View {
        let hasOwn: Bool = row.contracts.contains { (c: SupplierContractRow) -> Bool in c.isOwn }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                SupplierGoodPicture(good: row.good, name: row.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(row.name).mbText(.name)
                    Text("Uses about \(row.weeklyUnits) \(row.unitName) a week \u{00B7} \(row.onHand) in stock")
                        .mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBStatusPill(text: row.isCovered ? "Supplied" : "No supplier", state: row.isCovered ? .ok : .bad)
            }
            ForEach(row.contracts) { (c: SupplierContractRow) in contractLine(c, row, cur) }
            HStack(spacing: MB.Space.s) {
                Button("Choose supplier") { sheet = .pick(row.good.rawValue) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("suppliers-choose-\(row.good.rawValue)")
                if row.ownStock > 0 && !hasOwn {
                    Button("Use my own") { useOwn(row) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("suppliers-own-\(row.good.rawValue)")
                }
                Button("Order once") { sheet = .order(row.good.rawValue) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("suppliers-once-\(row.good.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
    }

    private func contractLine(_ c: SupplierContractRow, _ row: SupplierGoodRow, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(c.isOwn ? "Your own farms and factories" : c.sellerName).mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(c.isOwn ? "At cost" : SupplierWords.perPack(c.priceAfterGroup, packUnits: row.packUnits, packName: row.packName, cur))
                    .mbText(.rowFigure, color: MB.inkBright)
            }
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
        .padding(.vertical, MB.Space.xs)
    }

    private func contractNote(_ c: SupplierContractRow) -> String {
        let weeks: String = c.weeksLeft == 1 ? "1 week left" : "\(c.weeksLeft) weeks left"
        if c.isOwn { return "Takes what your buildings hold \u{00B7} \(weeks)" }
        return "Delivery \(SupplierWords.lead(c.leadDays).lowercased()) \u{00B7} up to \(c.unitsPerWeek) a week \u{00B7} \(weeks)"
    }

    private func pickCheapest() {
        let id: Int = company.id
        let signed: Int = store.act { (e: inout GameEngine) -> Int in e.supplierPickCheapest(companyID: id) } ?? 0
        store.show(signed > 0 ? "Suppliers picked." : "No supplier is selling what is missing right now.", tone: signed > 0 ? "good" : "warn")
    }

    private func useOwn(_ row: SupplierGoodRow) {
        let id: Int = company.id
        let good: GoodID = row.good
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good, choice: SupplierRules.Choice()) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Your own production now supplies this.", tone: "good") }
    }

    private func confirmEnd(_ c: SupplierContractRow, _ row: SupplierGoodRow, _ cur: Currency) {
        let id: Int = company.id
        let good: GoodID = row.good
        let seller: String? = c.sellerID
        let message: String = c.cancelFee > 0 ? "Ending early costs \(cur.short(c.cancelFee)), two weeks of the order." : "Nothing is charged."
        pending = PendingAction(title: "End this supply?", message: message, button: "End supply", destructive: true, amount: c.cancelFee > 0 ? c.cancelFee : nil, currency: cur) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierEnd(companyID: id, good: good, sellerID: seller) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}

struct SupplierPickSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var goodID: String
    var onPick: (String) -> Void

    var body: some View {
        let good = GoodID(rawValue: goodID)
        let offers: [SupplierOffer] = (store.engine?.supplierOffers(companyID: companyID, good: good) ?? []).sorted { (a: SupplierOffer, b: SupplierOffer) -> Bool in a.listedPrice < b.listedPrice }
        let cur: Currency? = store.engine.flatMap { (e: GameEngine) -> Currency? in e.state.company(companyID).map { (c: Company) -> Currency in e.currency(for: c) } }
        let name: String = store.engine?.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }?.name ?? goodID
        Group {
            if let cur, !offers.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    ForEach(offers) { (o: SupplierOffer) in
                        let word = SupplierWords.priceWord(price: o.listedPrice, reference: o.referencePrice)
                        Button { onPick(o.sellerID) } label: {
                            HStack(spacing: MB.Space.m) {
                                SupplierGoodPicture(good: good, name: name)
                                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                    Text(o.sellerName).mbText(.name)
                                    Text(SupplierWords.perPack(o.listedPrice, packUnits: o.packUnits, packName: o.packName, cur)).mbText(.rowFigure, color: MB.inkBright)
                                }
                                Spacer(minLength: MB.Space.s)
                                MBStatusPill(text: word.text, state: word.state)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("supplier-offer-\(o.sellerID)")
                    }
                }
            } else {
                MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
            }
        }
    }
}

struct SupplierOrderSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var goodID: String
    var onDone: () -> Void
    @State private var sellerID: String?
    @State private var packs: Double = 1

    var body: some View {
        let good = GoodID(rawValue: goodID)
        let offers: [SupplierOffer] = (store.engine?.supplierOffers(companyID: companyID, good: good) ?? []).sorted { (a: SupplierOffer, b: SupplierOffer) -> Bool in a.listedPrice < b.listedPrice }
        let cur: Currency? = store.engine.flatMap { (e: GameEngine) -> Currency? in e.state.company(companyID).map { (c: Company) -> Currency in e.currency(for: c) } }
        let name: String = store.engine?.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }?.name ?? goodID
        let chosen: SupplierOffer? = offers.first { (o: SupplierOffer) -> Bool in o.sellerID == (sellerID ?? offers.first?.sellerID) }
        Group {
            if let cur, let chosen {
                let maxPacks: Double = max(1, Double(chosen.available / max(1, chosen.packUnits)).rounded(.down))
                let count: Double = min(max(1, packs), maxPacks)
                let units: Int = Int(count) * chosen.packUnits
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    ForEach(offers) { (o: SupplierOffer) in
                        MBChoiceRow(title: o.sellerName, subtitle: SupplierWords.perPack(o.listedPrice, packUnits: o.packUnits, packName: o.packName, cur),
                                    selected: o.sellerID == chosen.sellerID, thumb: nil) { sellerID = o.sellerID }
                    }
                    HStack {
                        Text("\(Int(count)) \u{00D7} \(chosen.packName) of \(name)").mbText(.cardTitle)
                        Spacer(minLength: MB.Space.s)
                        Text(cur.short(Double(units) * chosen.listedPrice)).mbText(.rowFigure, color: MB.inkBright)
                    }
                    MBSlider(value: Binding(get: { count }, set: { (v: Double) in packs = v.rounded() }), range: 1...max(2, maxPacks), step: 1, marks: [], label: "Packs")
                }
                .mbSheetFooter {
                    Button("Order") { order(chosen, units) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("supplier-order-apply")
                }
            } else {
                MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
            }
        }
    }

    private func order(_ o: SupplierOffer, _ units: Int) {
        let id: Int = companyID
        let good = GoodID(rawValue: goodID)
        let seller: String = o.sellerID
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierOrderOnce(companyID: id, good: good, sellerID: seller, quantity: units) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Ordered. It arrives tomorrow.", tone: "good"); onDone() }
    }
}
