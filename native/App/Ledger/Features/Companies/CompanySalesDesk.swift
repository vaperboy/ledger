import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SalesDeskPageSummary: ScreenSummary {
    struct Price: Equatable, Identifiable {
        var id: String
        var name: String
        var list: Double?
        var reference: Double
        var weeklyOutput: Int
        var madeLastWeek: Int
        var committed: Int
        var soldLastWeek: Int
        var soldUnitPrice: Double?
        var free: Int
    }

    struct Order: Equatable, Identifiable {
        var id: String
        var buyer: String
        var product: String
        var quantity: Int
        var offered: Double
        var counter: Double?
        var listed: Double?
        var weeks: Int
        var history: String
        var free: Int
        var waiting: Bool
        var thread: String?
        var person: Persona
    }

    struct Delivery: Equatable, Identifiable {
        var id: String
        var buyer: String
        var product: String
        var quantity: Int
        var unit: Double
        var endsIn: Int
        var managed: Bool
    }

    struct Shortage: Equatable, Identifiable {
        var id: String
        var name: String
        var output: Int
        var promised: Int
    }

    struct Decision: Equatable, Identifiable {
        enum Outcome: Equatable { case accepted, countered(Double), declined, lapsed }
        var id: String
        var buyer: String
        var product: String
        var quantity: Int
        var outcome: Outcome
        var canOverride: Bool
    }

    struct Buyer: Equatable, Identifiable {
        var id: String
        var name: String
    }

    var prices: [Price]
    var orders: [Order]
    var deliveries: [Delivery]
    var shortages: [Shortage]
    var decisions: [Decision]
    var buyers: [Buyer]
    var staff: [DeskStaffMember]
    var rules: DeskRules
    var managerName: String?
    var freeUnits: Int

    static func build(_ e: GameEngine, companyID: Int) -> SalesDeskPageSummary? {
        guard let d = e.salesDesk(companyID: companyID) else { return nil }
        let names: [String: String] = Dictionary(uniqueKeysWithValues: d.products.map { (p: DeskProduct) -> (String, String) in (p.id, p.name) })
        let listed: [String: Double] = Dictionary(uniqueKeysWithValues: d.products.compactMap { (p: DeskProduct) -> (String, Double)? in p.listPrice.map { (p.id, $0) } })
        let free: [String: Int] = Dictionary(uniqueKeysWithValues: d.products.map { (p: DeskProduct) -> (String, Int) in (p.id, p.free) })
        let everything: [DeskRequest] = d.open + d.accepted + d.closed
        func history(_ r: DeskRequest) -> String {
            let past: [DeskRequest] = d.closed.filter { (x: DeskRequest) -> Bool in x.buyerKey == r.buyerKey && x.id != r.id }
            let finished: Int = past.filter { (x: DeskRequest) -> Bool in x.status == .ended }.count
            let turned: Int = past.filter { (x: DeskRequest) -> Bool in x.status == .declined }.count
            if finished + turned == 0 { return "New buyer" }
            var parts: [String] = []
            if finished > 0 { parts.append("\(finished) finished") }
            if turned > 0 { parts.append("\(turned) turned down") }
            return parts.joined(separator: ", ")
        }
        let prices: [Price] = d.products.map { (p: DeskProduct) -> Price in
            Price(id: p.id, name: p.name, list: p.listPrice, reference: p.referencePrice, weeklyOutput: p.weeklyOutput, madeLastWeek: p.madeLastWeek, committed: p.committed,
                  soldLastWeek: p.soldLastWeek, soldUnitPrice: p.soldUnitPrice, free: p.free)
        }
        let orders: [Order] = d.open.map { (r: DeskRequest) -> Order in
            Order(id: r.id, buyer: r.buyerName, product: names[r.product] ?? r.product, quantity: r.quantity, offered: r.offered, counter: r.counter,
                  listed: listed[r.product], weeks: r.weeks, history: history(r), free: free[r.product] ?? 0, waiting: r.status == .countered,
                  thread: r.remote ? r.id : nil, person: e.deskBuyer(r, companyID: companyID))
        }
        let deliveries: [Delivery] = d.accepted.sorted { (a: DeskRequest, b: DeskRequest) -> Bool in (a.endWeek ?? Int.max) < (b.endWeek ?? Int.max) }.map { (r: DeskRequest) -> Delivery in
            Delivery(id: r.id, buyer: r.buyerName, product: names[r.product] ?? r.product, quantity: r.quantity, unit: r.unitPrice,
                     endsIn: max(0, (r.endWeek ?? d.week) - d.week), managed: r.managerDecision(week: d.week))
        }
        let shortages: [Shortage] = d.products.compactMap { (p: DeskProduct) -> Shortage? in
            p.committed > p.weeklyOutput ? Shortage(id: p.id, name: p.name, output: p.weeklyOutput, promised: p.committed) : nil
        }
        let decisions: [Decision] = d.managerID == nil ? [] : everything.filter { (r: DeskRequest) -> Bool in r.managerDecision(week: d.week) }.map { (r: DeskRequest) -> Decision in
            let outcome: Decision.Outcome
            switch r.status {
            case .countered: outcome = .countered(r.counter ?? r.offered)
            case .declined: outcome = .declined
            case .lapsed, .ended: outcome = .lapsed
            default: outcome = .accepted
            }
            let overridable: Bool = r.status == .countered || (!r.remote && (r.status == .accepted || r.status == .declined))
            return Decision(id: r.id, buyer: r.buyerName, product: names[r.product] ?? r.product, quantity: r.quantity, outcome: outcome, canOverride: overridable)
        }
        var seen: Set<String> = []
        let buyers: [Buyer] = (everything.map { (r: DeskRequest) -> Buyer in Buyer(id: r.buyerKey, name: r.buyerName) }
            + d.rules.priorityBuyers.map { (k: String) -> Buyer in Buyer(id: k, name: everything.first { (r: DeskRequest) -> Bool in r.buyerKey == k }?.buyerName ?? k) })
            .filter { (b: Buyer) -> Bool in seen.insert(b.id).inserted }
        return SalesDeskPageSummary(prices: prices, orders: orders, deliveries: deliveries, shortages: shortages, decisions: decisions, buyers: buyers, staff: d.staff,
                                    rules: d.rules, managerName: d.managerName, freeUnits: d.freeUnits)
    }
}

enum SalesDeskSheet: Identifiable, Equatable {
    case price(String)
    case counter(String)
    case rules
    case manager

    var id: String {
        switch self {
        case .price(let p): return "price-" + p
        case .counter(let r): return "counter-" + r
        case .rules: return "rules"
        case .manager: return "manager"
        }
    }
}

struct CompanySalesDesk: View {
    @Environment(GameStore.self) var store
    var company: Company
    @State private var sheet: SalesDeskSheet?

    var body: some View {
        let id: Int = company.id
        let summary: SalesDeskPageSummary? = store.summary("desk.\(id)") { (e: GameEngine) -> SalesDeskPageSummary? in SalesDeskPageSummary.build(e, companyID: id) }.flatMap { $0 }
        let cur: Currency? = store.engine?.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let summary, let cur {
                pricesSection(summary, cur)
                ordersSection(summary, cur)
                deliveriesSection(summary, cur)
                if !summary.shortages.isEmpty { shortageSection(summary) }
                stockSection(summary)
                managerSection(summary)
            } else {
                MBSkeletonCard(kind: .wide)
            }
        }
        .mbSheet(item: $sheet, title: { (s: SalesDeskSheet) -> String in title(s) }, detent: .fit) { (s: SalesDeskSheet) in
            SalesDeskSheetContent(companyID: id, sheet: s).environment(store)
        }
    }

    private func title(_ s: SalesDeskSheet) -> String {
        switch s {
        case .price: return "List price"
        case .counter: return "Counter offer"
        case .rules: return "Manager rules"
        case .manager: return "Sales manager"
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
        }
    }

    private func ordersSection(_ s: SalesDeskPageSummary, _ cur: Currency) -> some View {
        section("Requests") {
            if s.orders.isEmpty {
                MBEmptyState.nothingYet(title: s.prices.contains { $0.list != nil } ? "No requests waiting." : "List a price to get requests.")
                    .accessibilityIdentifier("desk-empty-orders")
            }
            ForEach(Array(s.orders.enumerated()), id: \.element.id) { (n: Int, o: SalesDeskPageSummary.Order) in
                if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                orderRow(o, cur)
            }
        }
    }

    private func orderRow(_ o: SalesDeskPageSummary.Order, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: o.buyer, subtitle: "\(DeskCrates.text(o.quantity)) of \(o.product) a week for \(o.weeks) \(o.weeks == 1 ? "week" : "weeks") · \(o.history)", leading: {
                MBIconView(.team, size: MB.Icon.m, color: MB.inkSoft)
            }, trailing: {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    MBMoney(amount: o.counter ?? o.offered, currency: cur, role: .rowFigure)
                    Text(priceNote(o)).mbText(.caption, color: priceTone(o))
                }
            })
            PersonaCard(persona: o.person, role: "Buyer")
            if let thread = o.thread {
                Button("Open chat") { store.push(.dealChat(thread, o.buyer)) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("desk-chat-\(o.id)")
            }
            if o.waiting {
                Text("Waiting for \(o.buyer) to answer your counter.").mbText(.caption, color: MB.inkSoft)
                Button("Withdraw") { respond(o.id, .decline) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("desk-withdraw-\(o.id)")
            } else {
                HStack(spacing: MB.Space.s) {
                    Button("Accept") { respond(o.id, .accept) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .small))
                        .accessibilityIdentifier("desk-accept-\(o.id)")
                    Button("Counter") { sheet = .counter(o.id) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("desk-counter-\(o.id)")
                    Button("Decline") { respond(o.id, .decline) }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier("desk-decline-\(o.id)")
                }
            }
        }
        .padding(.bottom, MB.Space.s)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("desk-order-\(o.id)")
    }

    private func priceNote(_ o: SalesDeskPageSummary.Order) -> String {
        guard let listed = o.listed, listed > 0 else { return "Per unit" }
        let share: Int = Int(((o.counter ?? o.offered) / listed * 100).rounded())
        return share == 100 ? "At your price" : "\(share)% of your price"
    }

    private func priceTone(_ o: SalesDeskPageSummary.Order) -> Color {
        guard let listed = o.listed else { return MB.inkSoft }
        return (o.counter ?? o.offered) >= listed ? MB.gain : MB.caution
    }

    private func shortageSection(_ s: SalesDeskPageSummary) -> some View {
        section("Promised against output") {
            ForEach(Array(s.shortages.enumerated()), id: \.element.id) { (n: Int, x: SalesDeskPageSummary.Shortage) in
                if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                MBRow(title: x.name, subtitle: "Makes \(x.output) a week · promised \(x.promised)", leading: {
                    MBIconView(.warning, size: MB.Icon.m, color: MB.caution)
                }, trailing: {
                    MBStatusPill(text: "Short \(x.promised - x.output)", state: .bad)
                })
                .accessibilityIdentifier("desk-short-\(x.id)")
            }
            MBHairline()
            Text(allocationRule(s.rules)).mbText(.caption, color: MB.inkSoft).padding(.vertical, MB.Space.s)
        }
    }

    private func allocationRule(_ r: DeskRules) -> String {
        let share: String = r.maxBuyerShare < 1 ? " No buyer gets more than \(Int((r.maxBuyerShare * 100).rounded()))%." : ""
        let first: String = r.priorityBuyers.isEmpty ? "Highest price first." : "Priority buyers first, then highest price."
        return first + share
    }

    private func deliveriesSection(_ s: SalesDeskPageSummary, _ cur: Currency) -> some View {
        section("Deliveries") {
            if s.deliveries.isEmpty {
                MBEmptyState.nothingYet(title: "No weekly deliveries yet.").accessibilityIdentifier("desk-empty-deliveries")
            }
            ForEach(Array(s.deliveries.enumerated()), id: \.element.id) { (n: Int, x: SalesDeskPageSummary.Delivery) in
                if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                MBRow(title: x.buyer, subtitle: "\(DeskCrates.text(x.quantity)) of \(x.product) a week · \(x.endsIn == 0 ? "ends this week" : "ends in \(x.endsIn) \(x.endsIn == 1 ? "week" : "weeks")")", leading: {
                    MBIconView(.truck, size: MB.Icon.m, color: MB.inkSoft)
                }, trailing: {
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        MBMoney(amount: x.unit * Double(x.quantity), currency: cur, role: .rowFigure)
                        Text("a week").mbText(.caption, color: MB.inkSoft)
                    }
                })
                .accessibilityIdentifier("desk-delivery-\(x.id)")
            }
        }
    }

    private func pricesSection(_ s: SalesDeskPageSummary, _ cur: Currency) -> some View {
        section("Wholesale prices") {
            ForEach(Array(s.prices.enumerated()), id: \.element.id) { (n: Int, p: SalesDeskPageSummary.Price) in
                if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                Button { sheet = .price(p.id) } label: {
                    MBRow(title: p.name, subtitle: "\(DeskCrates.text(p.madeLastWeek)) made last week · \(p.free) free", chevron: true, leading: {
                        MBIconView(.forSale, size: MB.Icon.m, color: MB.inkSoft)
                    }, trailing: {
                        if let list = p.list {
                            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                                MBMoney(amount: list, currency: cur, role: .rowFigure)
                                Text("a crate").mbText(.caption, color: MB.inkSoft)
                            }
                        } else {
                            Text("Not listed").mbText(.caption, color: MB.inkSoft)
                        }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("desk-price-\(p.id)")
            }
        }
    }

    private func stockSection(_ s: SalesDeskPageSummary) -> some View {
        section("Stock") {
            MBRow(title: "\(DeskCrates.text(s.freeUnits)) a week free", subtitle: "Made by the company and not promised to anyone.", leading: {
                MBIconView(.opsBox, size: MB.Icon.m, color: MB.inkSoft)
            })
            .accessibilityIdentifier("desk-free")
        }
    }

    @ViewBuilder private func managerSection(_ s: SalesDeskPageSummary) -> some View {
        if let name = s.managerName {
            section("Sales manager") {
                MBRow(title: name, subtitle: "Reviews new requests each week", leading: {
                    MBIconView(.team, size: MB.Icon.m, color: MB.brass)
                }, trailing: {
                    MBStatusPill(text: "In charge", state: .live)
                })
                MBHairline().padding(.leading, MBRowMetrics.separatorInset)
                ruleRow("Accepts from", "\(Int((s.rules.minPriceShare * 100).rounded()))% of your price")
                ruleRow("Priority buyers", s.rules.priorityBuyers.isEmpty ? "None" : s.buyers.filter { s.rules.priorityBuyers.contains($0.id) }.map(\.name).joined(separator: ", "))
                ruleRow("Most for one buyer", "\(Int((s.rules.maxBuyerShare * 100).rounded()))% of output")
                HStack(spacing: MB.Space.s) {
                    Button("Change rules") { sheet = .rules }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("desk-rules")
                    Button("Take it back") { setManager(nil) }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier("desk-manager-remove")
                }
                .padding(.vertical, MB.Space.s)
                decisionRows(s)
            }
        } else {
            section("Sales manager") {
                Button { sheet = .manager } label: {
                    MBRow(title: "No manager", subtitle: "Pick someone on your team to run the desk.", chevron: true, leading: {
                        MBIconView(.personPlus, size: MB.Icon.m, color: MB.inkSoft)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("desk-manager-add")
            }
        }
    }

    private func ruleRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.body, color: MB.ink).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, MB.Space.xs)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func decisionRows(_ s: SalesDeskPageSummary) -> some View {
        MBHairline()
        Text("Decided this week").mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.s)
        if s.decisions.isEmpty {
            MBEmptyState.nothingYet(title: "No decisions yet.").accessibilityIdentifier("desk-empty-decisions")
        }
        ForEach(Array(s.decisions.enumerated()), id: \.element.id) { (n: Int, x: SalesDeskPageSummary.Decision) in
            if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
            decisionRow(x)
        }
    }

    private func decisionRow(_ x: SalesDeskPageSummary.Decision) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: x.buyer, subtitle: "\(DeskCrates.text(x.quantity)) of \(x.product)", trailing: {
                MBStatusPill(text: outcomeText(x.outcome), state: outcomeState(x.outcome))
            })
            if x.canOverride {
                HStack(spacing: MB.Space.s) {
                    if x.outcome == .declined { Button("Accept anyway") { respond(x.id, .accept) }.buttonStyle(MBSecondaryButtonStyle(size: .small)) }
                    if x.outcome == .accepted { Button("Cancel it") { respond(x.id, .decline) }.buttonStyle(MBSecondaryButtonStyle(size: .small)) }
                    if case .countered = x.outcome { Button("Withdraw") { respond(x.id, .decline) }.buttonStyle(MBSecondaryButtonStyle(size: .small)) }
                }
                .accessibilityIdentifier("desk-override-\(x.id)")
            }
        }
        .padding(.bottom, MB.Space.s)
    }

    private func outcomeText(_ o: SalesDeskPageSummary.Decision.Outcome) -> String {
        switch o {
        case .accepted: return "Accepted"
        case .countered: return "Countered"
        case .declined: return "Declined"
        case .lapsed: return "Lapsed"
        }
    }

    private func outcomeState(_ o: SalesDeskPageSummary.Decision.Outcome) -> MBStatusPill.State {
        switch o {
        case .accepted: return .ok
        case .countered: return .tight
        case .declined: return .bad
        case .lapsed: return .closed
        }
    }

    private func respond(_ requestID: String, _ answer: SalesDeskAnswer) {
        let id: Int = company.id
        let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in
            switch answer {
            case .accept: return e.acceptDeskRequest(companyID: id, requestID: requestID)
            case .decline: return e.declineDeskRequest(companyID: id, requestID: requestID)
            }
        }
        if case .refused(let why)? = result {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        }
    }

    private func setManager(_ personID: Int?) {
        let id: Int = company.id
        let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in e.setDeskManager(companyID: id, personID: personID) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") }
    }
}

enum SalesDeskAnswer {
    case accept, decline
}

enum DeskCrates {
    static func text(_ n: Int) -> String { n == 1 ? "1 crate" : "\(n) crates" }
}
