import Foundation
import GameCore
import Countries
import Finance

public enum SalesWays {
    public enum Switch: Equatable, Sendable { case changed, notAWay, notSwitchable, notEnoughCash(Double), noCompany }

    static let switchable: Set<String> = ["platform", "members", "emergency", "upsell"]

    public struct Row: Equatable, Sendable {
        public var kind: String
        public var name: String
        public var isOn: Bool
        public var canSwitch: Bool
        public var detail: String
        public var cost: String = ""
    }

    static func ways(_ co: Company, _ w: World) -> [Balance.SalesWay] { w.balance.salesWays[co.type] ?? [] }

    public static func rows(_ s: GameState, companyID: Int, data: GameData) -> [Row] {
        guard let co = s.company(companyID) else { return [] }
        let w = World(state: s, data: data)
        let cur = w.currency(co)
        let sw = co.value(CompanyKey.salesWays)
        return ways(co, w).filter { $0.kind != "contract" && $0.kind != "offer" }.map { (way: Balance.SalesWay) -> Row in
            let on = sw["on"][way.kind].bool
            var detail = ""
            var cost = ""
            switch way.kind {
            case "platform":
                detail = "About \(Figures.percent(way.options["lift"] ?? 0.2, decimals: 0)) more customers, \(Figures.percent(way.options["fee"] ?? 0.2, decimals: 0)) commission on them"
                cost = "\(Figures.percent(way.options["fee"] ?? 0.2, decimals: 0)) commission"
            case "members":
                detail = (on ? "\(Int(saturating: jsRound(sw["mem"].double))) members" : "Not offered") + ", perks cost 2% of sales"
                cost = "Perks cost 2% of sales"
            case "emergency":
                detail = "On call \(cur.amount(cur.scaledPrice(2500))) a week, urgent jobs pay half again"
                cost = "On call \(cur.amount(cur.scaledPrice(2500))) a week"
            case "upsell":
                detail = "About \(Figures.percent(way.options["u"] ?? 0.08, decimals: 0)) extra per sale" + (sw["paidUp"].bool ? "" : ", set-up \(cur.amount(cur.scaledPrice(12000)))")
                cost = sw["paidUp"].bool ? "Set-up paid" : "Set-up \(cur.amount(cur.scaledPrice(12000)))"
            case "referral":
                detail = VolumeContracts.ratingFactor(co) < 0.2 ? "Too few happy customers" : "About \(jsRound(sw["ref"].double * 10) / 10) a week"
            case "peak":
                detail = "Busy in months " + way.peakMonths.map { String($0) }.joined(separator: ", ")
            default:
                break
            }
            return Row(kind: way.kind, name: way.name, isOn: on, canSwitch: switchable.contains(way.kind), detail: detail, cost: cost)
        }
    }

    @discardableResult
    public static func setOn(_ s: inout GameState, companyID: Int, kind: String, on: Bool, data: GameData) -> Switch {
        guard let i = s.companyIndex(companyID) else { return .noCompany }
        let co = s.companies[i]
        let w = World(state: s, data: data)
        guard let way = ways(co, w).first(where: { $0.kind == kind }) else { return .notAWay }
        guard switchable.contains(kind) else { return .notSwitchable }
        var sw = VolumeContracts.store(co)
        if sw["on"][kind].bool == on { return .changed }
        if on, kind == "upsell", !sw["paidUp"].bool {
            let fee = w.currency(co).scaledPrice(12000)
            if s.cash < fee { return .notEnoughCash(fee) }
            Payments.companyPays(&s, companyID: companyID, amount: fee, category: "oth", label: "Set-up: \(way.name.lowercased())")
            sw["paidUp"] = 1
        }
        var onMap = sw["on"].object
        onMap[kind] = on ? 1 : 0
        sw["on"] = .object(onMap)
        VolumeContracts.addLog(&sw, week: s.week, "\(on ? "Started" : "Stopped"): \(way.name.lowercased()).")
        s.companies[i].set(CompanyKey.salesWays, sw)
        return .changed
    }

    static func weekly(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        let co = s.companies[i]
        guard co.status == .open else { return }
        let w = World(state: s, data: data)
        let list = ways(co, w)
        if list.isEmpty { return }
        func way(_ k: String) -> Balance.SalesWay? { list.first { $0.kind == k } }
        var sw = VolumeContracts.store(co)
        let on = sw["on"]
        let lw = co.lastWeek
        let rev = lw.revenue, units = lw.units
        let tk = Pricing.ticket(co, bd, w)
        let rating = VolumeContracts.ratingFactor(co)
        var changed = false
        let id = co.id

        if let pl = way("platform"), on["platform"].bool, rev > 0 {
            let lift = pl.options["lift"] ?? 0.2
            let fee = pl.options["fee"] ?? 0.2
            let brought = rev * lift / (1 + lift)
            Payments.companyPays(&s, companyID: id, amount: brought * fee, category: "oth")
        }
        if way("members") != nil {
            let mem = sw["mem"].double
            if on["members"].bool {
                sw["mem"] = .number(max(0, mem * 0.97 + units * 0.03 * (0.5 + rating)))
                if rev > 0 { Payments.companyPays(&s, companyID: id, amount: rev * 0.02, category: "oth") }
                changed = true
            } else if mem != 0 {
                sw["mem"] = .number(mem * 0.85)
                changed = true
            }
        }
        if way("referral") != nil {
            let ref = sw["ref"].double * 0.75 + units * 0.05 * rating
            if ref != sw["ref"].double { sw["ref"] = .number(ref); changed = true }
        }
        if way("emergency") != nil, on["emergency"].bool {
            Payments.companyPays(&s, companyID: id, amount: w.currency(co).scaledPrice(2500), category: "wages")
            if units > 0 { Payments.companyReceives(&s, companyID: id, amount: jsRound(units * 0.07 * tk * 0.5), category: "rev", label: nil) }
        }
        if let up = way("upsell"), on["upsell"].bool, rev > 0 {
            let x = jsRound(rev * (up.options["u"] ?? 0.08) * rating)
            Payments.companyReceives(&s, companyID: id, amount: x, category: "rev", label: nil)
            Payments.companyPays(&s, companyID: id, amount: x * 0.35, category: "cogs")
        }
        if let pk = way("peak") {
            let ahead = GameCalendar.month(week: s.week + 3) + 1, now = GameCalendar.month(week: s.week) + 1
            let year = GameCalendar.year(week: s.week)
            if pk.peakMonths.contains(ahead), !pk.peakMonths.contains(now), !(sw["peakY"].int == year && sw["peakM"].int == ahead) {
                sw["peakY"] = .number(Double(year)); sw["peakM"] = .number(Double(ahead))
                let boost = Int(saturating: jsRound((pk.options["b"] ?? 0.3) * 100))
                let room = lw.utilization > 0.8 ? " You are already near your limit, so plan for extra hands (seasonal workers are hired under Find workers)." : " You have the room to serve it."
                s.addMessage(from: co.name, title: "\(monthName(ahead)): \(pk.name.lowercased()) is coming",
                             body: "Customers come in waves in \(pk.peakMonths.map { monthName($0) }.joined(separator: " and ")): about \(Figures.percentPoints(Double(boost), decimals: 0)) more than usual.\(room)",
                             companyID: id, tone: "n")
                changed = true
            }
        }
        if changed || !co.value(CompanyKey.salesWays).isNull { s.companies[i].set(CompanyKey.salesWays, sw) }
    }

    static func monthName(_ m: Int) -> String {
        let names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        return names[max(0, min(11, m - 1))]
    }
}

public enum SalesChannel: String, CaseIterable, Equatable, Sendable {
    case consumers = "private"
    case business

    static let consumerDemand = 1.05
    static let consumerPrice = 0.985
    static let businessDemand = 0.5
    static let businessPrice = 1.12
    static let businessLumpiness = 0.5
    static let contractShareOfCapacity = 0.7
    static let contractWeeks = [4, 8, 13]

    public var title: String { self == .consumers ? "Private customers" : "Business customers" }

    public static let businessSuppliers: Set<String> = ["bakery", "brewery", "carclean", "carrepair", "cleaning", "courier", "electrician", "factory", "farm", "fuelstation", "furniture", "handy", "hardware", "laundry", "mktg", "oilgas", "plumber", "power", "salmon", "security", "staffing", "trucking", "vineyard", "webdev", "wh3pl", "wholesale", "butcher", "florist", "printer", "recycling"]

    public static let serviceSuppliers: Set<String> = ["carclean", "carrepair", "cleaning", "courier", "electrician", "handy", "laundry", "mktg", "plumber", "security", "staffing", "trucking", "webdev", "wh3pl"]

    public static let shopfrontTrades: Set<String> = ["bakery", "carclean", "handy", "carrepair", "hardware", "fuelstation", "butcher", "florist"]

    public static func canChoose(_ channel: SalesChannel, tradeID: String) -> Bool {
        channel == .consumers || (businessSuppliers.contains(tradeID) && !shopfrontTrades.contains(tradeID))
    }

    public static func options(tradeID: String) -> [SalesChannel] { allCases.filter { canChoose($0, tradeID: tradeID) } }

    static func takesContracts(_ co: Company) -> Bool { co.chosenChannel == .business }

    static func demandFactor(_ co: Company, week: Int, seed: Int) -> Double {
        switch co.chosenChannel {
        case nil: return 1
        case .consumers?: return consumerDemand
        case .business?: return businessDemand * (1 + businessLumpiness * (2 * HashedRandom.first("\(seed):chan:\(week):\(co.id)") - 1))
        }
    }

    static func priceFactor(_ co: Company) -> Double {
        switch co.chosenChannel {
        case nil: return 1
        case .consumers?: return consumerPrice
        case .business?: return businessPrice
        }
    }

    public static func refusal(_ s: GameState, companyID: Int, channel: SalesChannel) -> String? {
        guard let co = s.company(companyID) else { return "That company no longer exists." }
        if co.chosenChannel != nil || co.status != .setup { return "How you sell is chosen once, when the company starts." }
        if !canChoose(channel, tradeID: co.type) { return "This kind of company has nothing to supply to business customers." }
        return nil
    }

    @discardableResult
    public static func choose(_ s: inout GameState, companyID: Int, channel: SalesChannel) -> String? {
        if let why = refusal(s, companyID: companyID, channel: channel) { return why }
        guard let i = s.companyIndex(companyID) else { return "That company no longer exists." }
        s.companies[i].set("chan", channel.rawValue)
        return nil
    }
}

public extension Company {
    var chosenChannel: SalesChannel? {
        let v = str("chan")
        return v.isEmpty ? nil : SalesChannel(rawValue: v)
    }

    var channel: SalesChannel { chosenChannel ?? .consumers }
}

extension SalesChannel {
}
