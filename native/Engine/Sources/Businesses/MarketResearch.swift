import Foundation
import GameCore
import Countries
import Finance

public struct ResearchOption: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var cost: Double
    public var weeks: Int
}

public struct ResearchReport: Identifiable, Equatable, Sendable {
    public var id: Int
    public var optionID: String
    public var title: String
    public var day: Int
    public var findings: [String]
    public var facts: ResearchFacts?
}

public enum MarketResearch {
    static let key = "res27"
    static let keep = 12
    static let catalog: [(String, String, String, Double, Int)] = [
        ("forecast", "Demand forecast", "Where demand is heading over the next 8 weeks: season, the economy and fading competitor pressure.", 24, 3),
        ("rivals", "Competitor scan", "Who you compete with here, what they charge and what they are doing.", 16, 2),
        ("benchmark", "Your prices against others", "How your prices compare with the market and with each competing player.", 10, 1),
        ("product", "Best next product", "Which new product or service would earn you the most.", 32, 4),
    ]

    public static func options(_ s: GameState, companyID: Int, data: GameData) -> [ResearchOption] {
        guard let co = s.company(companyID), co.status == .open, data.catalog[co.type] != nil else { return [] }
        let cur = World(state: s, data: data).currency(co)
        let advisor = NewItemOptions.hasAdvisor(s, co)
        let scale = max(1, co.size.squareRoot())
        return catalog.map { c in
            let cost = (cur.scaledPrice(c.3 * 100) * scale).rounded()
            return ResearchOption(id: c.0, title: c.1, detail: c.2, cost: advisor ? (cost / 2).rounded() : cost, weeks: advisor ? max(1, (c.4 + 1) / 2) : c.4)
        }
    }

    public static func reports(_ co: Company) -> [ResearchReport] {
        co.value(key)["r"].array.map { ResearchReport(id: $0["i"].int, optionID: $0["o"].string, title: $0["t"].string, day: $0["d"].int, findings: $0["f"].array.map { $0.string }, facts: ResearchFacts(json: $0["x"])) }
    }

    public static func pending(_ co: Company) -> [(optionID: String, dueWeek: Int)] {
        co.value(key)["o"].array.map { ($0["o"].string, $0["due"].int) }
    }

    public static func refusal(_ s: GameState, companyID: Int, optionID: String, data: GameData) -> String? {
        guard let co = s.company(companyID), co.status == .open else { return "Only an open company can order research." }
        guard let o = options(s, companyID: companyID, data: data).first(where: { $0.id == optionID }) else { return "That report is not on offer." }
        if pending(co).contains(where: { $0.optionID == optionID }) { return "That report is already on its way." }
        if s.cash < o.cost { return "You do not have the cash for it yet." }
        return nil
    }

    public static func buy(_ s: inout GameState, companyID: Int, optionID: String, data: GameData) {
        guard let i = s.companyIndex(companyID), let o = options(s, companyID: companyID, data: data).first(where: { $0.id == optionID }) else { return }
        _ = Payments.companyPays(&s, companyID: companyID, amount: o.cost, category: "oth", label: "Market research: \(o.title)")
        var r = s.companies[i].value(key)
        if r.isNull { r = .object(["o": .array([]), "r": .array([])]) }
        var orders = r["o"].array
        orders.append(.object(["o": .string(optionID), "due": .number(Double(s.week + o.weeks))]))
        r["o"] = .array(orders)
        s.companies[i].set(key, r)
        s.note("\(s.companies[i].name) ordered a \(o.title.lowercased()); it arrives in \(o.weeks) week\(o.weeks == 1 ? "" : "s").", tone: "n", companyID: companyID)
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices {
            let orders = s.companies[i].value(key)["o"].array
            guard !orders.isEmpty else { continue }
            let due = orders.filter { s.week >= $0["due"].int }
            guard !due.isEmpty else { continue }
            var r = s.companies[i].value(key)
            r["o"] = .array(orders.filter { s.week < $0["due"].int })
            var list = r["r"].array
            for d in due {
                let id = d["o"].string
                guard let c = catalog.first(where: { $0.0 == id }) else { continue }
                var facts = ResearchFacts()
                let lines = s.companies[i].status == .open ? findings(s, s.companies[i], optionID: id, data: data, facts: &facts) : []
                let rid = s.makeID()
                list.append(.object(["i": .number(Double(rid)), "o": .string(id), "t": .string(c.1), "d": .number(Double(s.week * 7 + s.day)), "f": .array(lines.map { .string($0) }), "x": lines.isEmpty ? .null : facts.json]))
                let mid = s.addMessage(kind: "doc", from: "Market research", title: "\(c.1) ready for \(s.companies[i].name)", body: lines.joined(separator: "\n"), companyID: s.companies[i].id, tone: "good")
                if let k = s.messages.firstIndex(where: { $0.id == mid }) { s.messages[k].doc = document(optionID: id, title: c.1, company: s.companies[i], reportID: rid, lines: lines, state: s) }
            }
            if list.count > keep { list.removeFirst(list.count - keep) }
            r["r"] = .array(list)
            s.companies[i].set(key, r)
        }
    }

    static func document(optionID: String, title: String, company co: Company, reportID: Int, lines: [String], state s: GameState) -> InboxDocument {
        let topic = ["forecast": "Demand", "rivals": "Competitors", "benchmark": "Prices", "product": "Products"][optionID] ?? "Findings"
        let advice = [
            "forecast": "Plan stock and staff for this. Do not make big purchases before the season turns.",
            "rivals": "Watch the biggest one first. Answer a price cut with better value, not with a price war, unless you earn enough on each sale.",
            "benchmark": "Move items that are far from the market price back towards it, one step at a time. Watch sales for two weeks.",
            "product": "Take the top product first if it pays itself back in less than a year. Take the second one when the first is selling.",
        ][optionID] ?? "Review the findings with your manager."
        var sections = [InboxDocument.Section(heading: "Summary", lines: Array(lines.prefix(1)))]
        if lines.count > 1 { sections.append(InboxDocument.Section(heading: topic, lines: Array(lines.dropFirst()))) }
        sections.append(InboxDocument.Section(heading: "Recommendation", lines: [advice]))
        return InboxDocument(title: "\(title): \(co.name)", issuer: "Magnate Market Research", date: GameCalendar.dateString(week: s.week, dayOffset: s.day),
                             reference: "LMR-\(String(format: "%05d", reportID))", sections: sections)
    }

    static func pct(_ x: Double) -> String { Figures.percent(abs(x), decimals: 0) }

    static func compared(_ x: Double, more: String, less: String, same: String) -> String {
        abs(x) < 0.005 ? same : "\(pct(x)) \(x > 0 ? more : less)"
    }

    static func findings(_ s: GameState, _ co: Company, optionID: String, data: GameData, facts: inout ResearchFacts) -> [String] {
        guard let bd = data.catalog[co.type] else { return [] }
        let w = World(state: s, data: data)
        switch optionID {
        case "forecast": return forecast(s, co, bd, w, data, &facts)
        case "rivals": return competitorScan(s, co, bd, w, &facts)
        case "benchmark": return benchmark(s, co, bd, w, &facts)
        default: return bestProduct(s, co, bd, w, data, &facts)
        }
    }

    static func forecast(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World, _ data: GameData, _ facts: inout ResearchFacts) -> [String] {
        var later = w
        later.state.week += 8
        let seasonNow = DemandModel.season(bd, w, for: co), seasonLater = DemandModel.season(bd, later, for: co)
        let season = seasonNow > 0 ? seasonLater / seasonNow - 1 : 0
        let pressure = MarketPressure.demandMultiplier(co, week: s.week + 8) / max(0.01, MarketPressure.demandMultiplier(co, week: s.week)) - 1
        let econ = (1 - s.economy.demand) * 0.4 * 0.5
        let total = (1 + season) * (1 + pressure) * (1 + econ) - 1
        var out = ["In 8 weeks, \(compared(total, more: "more people want to buy from you than now", less: "fewer people want to buy from you than now", same: "about as many people want to buy from you as now"))."]
        out.append("The season: \(compared(season, more: "more", less: "less", same: "no change")). The economy: \(compared(econ, more: "more", less: "less", same: "no change")).")
        let now = MarketPressure.pressure(co, week: s.week)
        out.append(abs(now) < 0.005 ? "No competitor takes customers from you at the moment." : "Competitors take \(pct(now)) of your customers now. In 8 weeks it will be \(pct(MarketPressure.pressure(co, week: s.week + 8))).")
        facts.total = total
        facts.season = season
        facts.economy = econ
        facts.pressure = pressure
        facts.takenNow = max(0, -now)
        facts.takenLater = max(0, -MarketPressure.pressure(co, week: s.week + 8))
        return out
    }

    static func competitorScan(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World, _ facts: inout ResearchFacts) -> [String] {
        let players = Competitors.members(s, for: co).sorted { $0.size != $1.size ? $0.size > $1.size : $0.id < $1.id }
        facts.rivalCount = players.count
        facts.rivals = players.prefix(3).map {
            ResearchFacts.Rival(company: $0.companyName, owner: $0.ownerName, size: Competitors.sizeWord($0), health: $0.health.title, change: $0.priceFactor - 1, cheap: $0.cheapEntrant)
        }
        guard !players.isEmpty else { return ["No other player runs a company in your market right now."] }
        var out = ["\(players.count) competing player\(players.count == 1 ? "" : "s"). The biggest is \(players[0].companyName), run by \(players[0].ownerName)."]
        for p in players.prefix(3) {
            out.append("\(p.companyName) (\(p.ownerName)): \(Competitors.sizeWord(p).lowercased()), \(p.health.title.lowercased()), prices \(compared(p.priceFactor - 1, more: "over the market", less: "under the market", same: "at the market price"))\(p.cheapEntrant ? ", selling far below normal prices" : "").")
        }
        let launches = MarketPressure.pressure(co, week: s.week, kind: .launch) + MarketPressure.pressure(co, week: s.week, kind: .response)
        if launches > 0.0005 { out.append("Their moves take \(pct(launches)) of your customers now.") }
        facts.taken = max(0, launches)
        return out
    }

    static func benchmark(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World, _ facts: inout ResearchFacts) -> [String] {
        let mine = Pricing.priceIndex(co, w) / max(0.01, co.num("ig", 1))
        let mkt = s.rest[StateKey.cityMarkets]?[Competitors.key(co)]["pi"] ?? .null
        let market = mkt.isNull ? 1 : mkt.double
        let gap: Double = mine / max(0.01, market) - 1
        var out = ["Your prices are \(compared(gap, more: "higher than the market average", less: "lower than the market average", same: "the same as the market average"))."]
        facts.mine = mine / max(0.01, market) - 1
        let rivals = Competitors.members(s, for: co)
        facts.low = rivals.map({ $0.priceFactor }).min().map { $0 - 1 }
        facts.high = rivals.map({ $0.priceFactor }).max().map { $0 - 1 }
        facts.items = SalesItems.items(co, bd)
            .filter { abs($0.effectiveMultiplier - 1) >= 0.05 }
            .map { ResearchFacts.Item(name: $0.name, change: $0.effectiveMultiplier - 1) }
            .sorted { abs($0.change) != abs($1.change) ? abs($0.change) > abs($1.change) : $0.name < $1.name }
        if let lo = rivals.map({ $0.priceFactor }).min(), let hi = rivals.map({ $0.priceFactor }).max() {
            out.append("Competing players charge from \(compared(lo - 1, more: "more", less: "less", same: "the same")) to \(compared(hi - 1, more: "more", less: "less", same: "the same")) than the market.")
        }
        for it in SalesItems.items(co, bd) where abs(it.effectiveMultiplier - 1) >= 0.05 {
            out.append("\(it.name): \(compared(it.effectiveMultiplier - 1, more: "over", less: "under", same: "at")) its market price.")
        }
        if out.count == (rivals.isEmpty ? 1 : 2) { out.append("Your items are all at their market prices.") }
        return out
    }

    static func bestProduct(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World, _ data: GameData, _ facts: inout ResearchFacts) -> [String] {
        var best: [(name: String, profit: Double)] = []
        var services: Set<String> = []
        for svc in [false, true] {
            for o in NewItemOptions.list(s, companyID: co.id, isService: svc, data: data).options {
                best.append((o.name, NewItemOptions.estimate(s, co, bd, lift: NewItemOptions.variantLift, w: w).0))
                if svc { services.insert(o.name) }
            }
        }
        best.sort { $0.profit != $1.profit ? $0.profit > $1.profit : $0.name < $1.name }
        facts.products = best.prefix(2).map { ResearchFacts.Product(name: $0.name, profit: $0.profit, isService: services.contains($0.name)) }
        guard let top = best.first else { return ["Nothing new to add: you already sell what fits."] }
        let cur = w.currency(co)
        func line(_ b: (name: String, profit: Double)) -> String {
            "\(b.name): about \(cur.amount(b.profit)) more profit a week, on sale at once."
        }
        var out = ["Best next product: " + line(top)]
        if best.count > 1 { out.append("Next best: " + line(best[1])) }
        return out
    }
}
