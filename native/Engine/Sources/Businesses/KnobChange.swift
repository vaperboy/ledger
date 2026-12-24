import Foundation
import GameCore
import Countries
import Finance

public struct KnobChangeQuote: Equatable, Sendable {
    public struct Doc: Equatable, Sendable {
        public var id: String
        public var name: String
        public var fee: Double
        public var weeks: Int
    }
    public var knobID: String
    public var optionName: String
    public var transitionWeeks: Int
    public var capacityLoss: Double
    public var changeoverCost: Double
    public var documents: [Doc]
    public var onPaper: [String]
    public var blocked: String?
    public var cashShort: Bool
    public var monthlyRunningCost: Double = 0
    public var documentFees: Double { documents.reduce(0) { $0 + $1.fee } }
    public var totalCost: Double { changeoverCost + documentFees }
}

public enum KnobChangeOutcome: Equatable, Sendable {
    case done(KnobChangeQuote)
    case refused(String)
}

public enum KnobChange {
    public static let capacityDuringChangeover = 0.75

    static func transitionWeeks(from old: KnobOption?, to new: KnobOption) -> (weeks: Int, qualityUp: Bool) {
        func f(_ o: KnobOption?, _ k: String, _ d: Double) -> Double { o?.effects[k] ?? d }
        let shift = abs(log(f(new, "t", 1) / f(old, "t", 1))) + abs(log(f(new, "d", 1) / f(old, "d", 1))) + abs(f(new, "q", 0) - f(old, "q", 0)) / 10
        let weeks = shift < 0.15 ? 1 : shift < 0.5 ? 2 : shift < 1 ? 3 : 4
        return (weeks, f(new, "q", 0) > f(old, "q", 0))
    }

    public static func governedBy(_ s: GameState, _ co: Company, knob id: String) -> String? {
        let f = co.value(CompanyKey.franchisee)
        if f["fran"].bool, !f["knobStd"][id].isNull {
            return "Your franchise agreement with \(f["brandName"].isNull ? "the franchisor" : f["brandName"].string) fixes this: the brand dictates how its units sell."
        }
        return nil
    }

    public static func currentValue(_ co: Company, _ k: Knob) -> Int {
        co.value(CompanyKey.knobs)[k.id].isNull ? k.defaultIndex : co.value(CompanyKey.knobs)[k.id].int
    }

    public static func monthlyRunningCost(_ s: GameState, _ data: GameData, option: KnobOption) -> Double {
        let weekly = (option.effects["w"] ?? 0) * World(state: s, data: data).inflationIndex
        return weekly * 52 / 12
    }

    public static func quote(_ s: GameState, _ data: GameData, companyID: Int, knob knobID: String, value: Int) -> KnobChangeQuote? {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type], let k = bd.knobs.first(where: { $0.id == knobID }) else { return nil }
        let co = s.companies[i]
        let valid = k.isMulti ? (value >= 0 && value < (1 << k.options.count)) : k.options.indices.contains(value)
        guard valid else { return nil }
        let w = World(state: s, data: data)
        let cur = w.currency(co)
        let old = currentValue(co, k)
        let isOpen = co.status == .open

        var q = KnobChangeQuote(knobID: knobID, optionName: "", transitionWeeks: 0, capacityLoss: 0, changeoverCost: 0, documents: [], onPaper: [], blocked: nil, cashShort: false)
        var gained: [KnobOption] = []
        if k.isMulti {
            let added = value & ~old, removed = old & ~value
            gained = k.options.enumerated().filter { added & (1 << $0.offset) != 0 }.map { $0.element }
            let lost = k.options.enumerated().filter { removed & (1 << $0.offset) != 0 }.map { $0.element }
            q.optionName = (gained + lost).map { $0.name }.joined(separator: ", ")
            q.onPaper = lines(gained: gained, lost: lost)
            q.monthlyRunningCost = gained.reduce(0) { $0 + monthlyRunningCost(s, data, option: $1) } - lost.reduce(0) { $0 + monthlyRunningCost(s, data, option: $1) }
        } else {
            let oldO = k.options.indices.contains(old) ? k.options[old] : nil
            let newO = k.options[value]
            gained = [newO]
            q.optionName = newO.name
            q.onPaper = lines(gained: [newO], lost: oldO.map { [$0] } ?? [])
            q.monthlyRunningCost = monthlyRunningCost(s, data, option: newO) - (oldO.map { monthlyRunningCost(s, data, option: $0) } ?? 0)
            if isOpen && value != old {
                let t = transitionWeeks(from: oldO, to: newO)
                q.transitionWeeks = t.weeks
                q.capacityLoss = 1 - capacityDuringChangeover
                let base = max(cur.scaledPrice(8000), 0.6 * co.lastWeekRevenue)
                q.changeoverCost = cur.roundedStep(base * Double(t.weeks) * (t.qualityUp ? 1.4 : 1), about: 1000)
            }
        }
        if isOpen {
            for o in gained {
                for id in o.requiredDocs where !q.documents.contains(where: { $0.id == id }) {
                    let st = co.value(CompanyKey.documents)[id]["st"].string
                    guard st.isEmpty || st == "lapsed", !Documents.isSkipped(id, country: w.country(co)),
                          let dd = Documents.definition(id, country: w.country(co), tables: data.catalog.tables) else { continue }
                    q.documents.append(.init(id: id, name: dd.name, fee: Documents.cost(id, company: co, bd, w), weeks: Documents.waitWeeks(id, definition: dd, company: co, w)))
                }
            }
        }
        if value == old { q.blocked = "That is already the way you sell." }
        else if let why = governedBy(s, co, knob: knobID) { q.blocked = why }
        else if knobID == "hedge", isOpen, let end = EnergyModel.fixedUntil(co), s.week < end { q.blocked = "The price is fixed for \(Figures.counted(end - s.week, "more week", "more weeks"))." }
        else if !k.isMulti, isOpen, !co.value("hys56c").isNull, co.value("hys56c")["k"].string == knobID, Double(s.week) < co.value("hys56c")["end"].double {
            q.blocked = "Still changing over: wait until week \(co.value("hys56c")["end"].int) before changing this again."
        }
        else if s.cash < q.totalCost { q.cashShort = true; q.blocked = "Not enough cash: this needs \(cur.amount(q.totalCost))." }
        return q
    }

    static func lines(gained: [KnobOption], lost: [KnobOption]) -> [String] {
        func product(_ key: String) -> Double {
            gained.reduce(1) { $0 * ($1.effects[key] ?? 1) } / lost.reduce(1) { $0 * ($1.effects[key] ?? 1) }
        }
        func sum(_ key: String) -> Double { gained.reduce(0) { $0 + ($1.effects[key] ?? 0) } - lost.reduce(0) { $0 + ($1.effects[key] ?? 0) } }
        func pct(_ x: Double) -> String { Figures.percentChange((x - 1), decimals: 0) }
        var out: [String] = []
        let d = product("d"), t = product("t"), k = product("k"), q = sum("q"), c = sum("c"), w = sum("w")
        if abs(d - 1) >= 0.005 { out.append("Pull on customers: \(pct(d)) on paper") }
        if abs(t - 1) >= 0.005 { out.append("Average sale: \(pct(t)) on paper") }
        if abs(k - 1) >= 0.005 { out.append("Capacity: \(pct(k))") }
        if abs(q) >= 0.5 { out.append(q > 0 ? "Higher quality" : "Lower quality") }
        if c > 0.0005 { out.append("Higher cost of sales") } else if c < -0.0005 { out.append("Lower cost of sales") }
        if w > 0 { out.append("Adds running costs every week") } else if w < 0 { out.append("Cuts running costs") }
        return out
    }

    public static func apply(_ s: inout GameState, _ data: GameData, companyID: Int, knob knobID: String, value: Int) -> KnobChangeOutcome {
        guard let q = quote(s, data, companyID: companyID, knob: knobID, value: value), let i = s.companyIndex(companyID) else { return .refused("not a choice of this business") }
        if let why = q.blocked { return .refused(why) }
        var t = s
        let name = q.optionName
        if q.changeoverCost > 0 { Payments.companyPays(&t, companyID: companyID, amount: q.changeoverCost, category: "oth", label: "Changeover to \(name)") }
        for d in q.documents {
            let r = Documents.apply(d.id, companyID: companyID, state: &t, data: data)
            if r != .ok && r != .alreadyHeld { return .refused(r == .notEnoughCash ? "Not enough cash for the licence." : "A licence for this could not be applied for.") }
        }
        var knobs = t.companies[i].value(CompanyKey.knobs)
        knobs[knobID] = .number(Double(value))
        t.companies[i].set(CompanyKey.knobs, knobs)
        t.companies[i].set("chose", 1)
        if knobID == "hedge", value > 0, t.companies[i].status == .open { EnergyModel.startFixedTerm(&t.companies[i], week: t.week, inflationIndex: t.economy.inflationIndex) }
        if q.transitionWeeks > 0 {
            PriceMoves.addModifier(&t, i, key: "cap", multiplier: capacityDuringChangeover, weeks: Double(q.transitionWeeks + 1))
            t.companies[i].set("hys56c", .object(["n": .number(Double(q.transitionWeeks)), "end": .number(Double(t.week + q.transitionWeeks)), "k": .string(knobID), "to": .string(name)]))
        }
        if t.companies[i].status == .open {
            t.note("\(t.companies[i].name) now sells by \(name)\(q.transitionWeeks > 0 ? ": \(q.transitionWeeks) week\(q.transitionWeeks == 1 ? "" : "s") of reduced capacity while it settles" : "").", tone: "n", companyID: companyID)
        }
        s = t
        return .done(q)
    }
}
