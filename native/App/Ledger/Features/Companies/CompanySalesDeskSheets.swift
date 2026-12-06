import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SalesDeskSheetContent: View {
    @Environment(GameStore.self) var store
    @Environment(\.popupClose) private var close
    var companyID: Int
    var sheet: SalesDeskSheet

    var body: some View {
        let summary: SalesDeskPageSummary? = store.summary("desk.\(companyID)") { (e: GameEngine) -> SalesDeskPageSummary? in SalesDeskPageSummary.build(e, companyID: companyID) }.flatMap { $0 }
        if let e = store.engine, let co = e.state.company(companyID), let summary {
            let cur: Currency = e.currency(for: co)
            switch sheet {
            case .price(let id):
                if let p = summary.prices.first(where: { $0.id == id }) { DeskPriceSheet(companyID: companyID, price: p, currency: cur, done: { close?() }) }
            case .counter(let id):
                if let o = summary.orders.first(where: { $0.id == id }) { DeskCounterSheet(companyID: companyID, order: o, currency: cur, done: { close?() }) }
            case .rules:
                DeskRulesSheet(companyID: companyID, rules: summary.rules, buyers: summary.buyers, done: { close?() })
            case .manager:
                DeskManagerSheet(companyID: companyID, staff: summary.staff, done: { close?() })
            }
        }
    }
}

private enum DeskAmount {
    static func local(_ v: Double, _ cur: Currency) -> String { String(Int((v / cur.rate).rounded())) }

    static func parsed(_ t: String, _ cur: Currency) -> Double? {
        let digits: String = t.filter { $0.isNumber || $0 == "." }
        return Double(digits).map { $0 * cur.rate }
    }
}

struct DeskPriceSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var price: SalesDeskPageSummary.Price
    var currency: Currency
    var done: () -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(price.name).mbText(.cardTitle)
            VStack(spacing: 0) {
                MBRow(title: "Market price a crate") { MBMoney(amount: price.reference, currency: currency, role: .rowFigure) }
                MBRow(title: "Last week") {
                    if let unit = price.soldUnitPrice {
                        HStack(spacing: MB.Space.xs) {
                            Text("\(DeskCrates.text(price.soldLastWeek)) sold at").mbText(.rowFigure)
                            MBMoney(amount: unit, currency: currency, role: .rowFigure)
                        }
                    } else {
                        Text("Nothing sold").mbText(.rowFigure, color: MB.inkSoft)
                    }
                }
                MBRow(title: "Makes") { Text("\(DeskCrates.text(price.weeklyOutput)) a week").mbText(.rowFigure) }
                MBRow(title: "Made last week") { Text(DeskCrates.text(price.madeLastWeek)).mbText(.rowFigure) }
                MBRow(title: "Promised") { Text("\(DeskCrates.text(price.committed)) a week").mbText(.rowFigure) }
            }
            MBField(text: $text, suffix: "a crate", isAmount: true)
                .accessibilityIdentifier("desk-price-field")
            Button { save() } label: { Text(price.list == nil ? "List it" : "Save price").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("desk-price-save")
            if price.list != nil {
                Button { stop() } label: { Text("Stop selling").frame(maxWidth: .infinity) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("desk-price-remove")
            }
        }
        .onAppear { if text.isEmpty, let list = price.list { text = DeskAmount.local(list, currency) } }
    }

    private func save() {
        guard let value = DeskAmount.parsed(text, currency) else { return }
        let product: String = price.id
        let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in e.setDeskPrice(companyID: companyID, product: product, price: value) }
        switch result {
        case .done?: store.saved(price.name.lowercased() + " price"); done()
        case .refused(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
        case nil: break
        }
    }

    private func stop() {
        let product: String = price.id
        _ = store.act { (e: inout GameEngine) -> Bool in e.removeDeskPrice(companyID: companyID, product: product); return true }
        done()
    }
}

struct DeskCounterSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var order: SalesDeskPageSummary.Order
    var currency: Currency
    var done: () -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("\(order.buyer) · \(DeskCrates.text(order.quantity)) of \(order.product)").mbText(.cardTitle)
            VStack(spacing: 0) {
                MBRow(title: "They offer") { MBMoney(amount: order.offered, currency: currency, role: .rowFigure) }
                if let listed = order.listed {
                    MBRow(title: "Your price") { MBMoney(amount: listed, currency: currency, role: .rowFigure) }
                }
            }
            MBField(text: $text, suffix: "a crate", isAmount: true)
                .accessibilityIdentifier("desk-counter-field")
            Button { send() } label: { Text("Send counter").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("desk-counter-send")
        }
        .onAppear { if text.isEmpty { text = DeskAmount.local(order.listed ?? order.offered, currency) } }
    }

    private func send() {
        guard let value = DeskAmount.parsed(text, currency) else { return }
        let id: String = order.id
        let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in e.counterDeskRequest(companyID: companyID, requestID: id, price: value) }
        switch result {
        case .done?: done()
        case .refused(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
        case nil: break
        }
    }
}

struct DeskRulesSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var rules: DeskRules
    var buyers: [SalesDeskPageSummary.Buyer]
    var done: () -> Void
    @State private var floor = 90.0
    @State private var share = 100.0
    @State private var priority: Set<String> = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(spacing: 0) {
                MBRow(title: "Accept from", subtitle: "Share of your list price") {
                    MBStepper(value: $floor, range: (DeskRules.floorRange.lowerBound * 100)...(DeskRules.floorRange.upperBound * 100), step: 5, unit: "%", label: "Lowest price share")
                }
                MBRow(title: "Most for one buyer", subtitle: "Share of stock when short") {
                    MBStepper(value: $share, range: (DeskRules.shareRange.lowerBound * 100)...(DeskRules.shareRange.upperBound * 100), step: 10, unit: "%", label: "Largest buyer share")
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Priority buyers").mbText(.overline, color: MB.inkSoft)
                if buyers.isEmpty {
                    Text("Buyers show here after their first request.").mbText(.caption, color: MB.inkSoft)
                } else {
                    WrapRow(spacing: MB.Space.s) {
                        ForEach(buyers) { (b: SalesDeskPageSummary.Buyer) in
                            MBChip(title: b.name, isSelected: priority.contains(b.id)) {
                                if priority.contains(b.id) { priority.remove(b.id) } else { priority.insert(b.id) }
                            }
                        }
                    }
                }
            }
            Button { save() } label: { Text("Save rules").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("desk-rules-save")
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            floor = (rules.minPriceShare * 100).rounded()
            share = (rules.maxBuyerShare * 100).rounded()
            priority = Set(rules.priorityBuyers)
        }
    }

    private func save() {
        let ordered: [String] = buyers.map(\.id).filter { priority.contains($0) }
        let next = DeskRules(minPriceShare: floor / 100, priorityBuyers: ordered, maxBuyerShare: share / 100)
        let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in e.setDeskRules(companyID: companyID, rules: next) }
        switch result {
        case .done?: store.saved("manager rules"); done()
        case .refused(let why)?: store.show(why, tone: "warn")
        case nil: break
        }
    }
}

struct DeskManagerSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var staff: [DeskStaffMember]
    var done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if staff.isEmpty {
                MBEmptyState.nothingYet(title: "No one works here yet. Hire someone first.")
                    .accessibilityIdentifier("desk-empty-staff")
            }
            ForEach(Array(staff.enumerated()), id: \.element.id) { (n: Int, p: DeskStaffMember) in
                if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                Button { pick(p.id) } label: {
                    MBRow(title: p.name, subtitle: p.role.isEmpty ? nil : p.role, chevron: true, leading: {
                        MBIconView(.person, size: MB.Icon.m, color: MB.inkSoft)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("desk-staff-\(p.id)")
            }
        }
    }

    private func pick(_ id: Int) {
        let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in e.setDeskManager(companyID: companyID, personID: id) }
        switch result {
        case .done?: done()
        case .refused(let why)?: store.show(why, tone: "warn")
        case nil: break
        }
    }
}
