import Foundation
import GameCore
import Countries
import Finance

public enum DeskStatus: String, Sendable {
    case open, countered, accepted, delivered, declined, lapsed, short
}

public struct DeskRequest: Identifiable, Equatable, Sendable {
    public var id: String
    public var buyerKey: String
    public var buyerName: String
    public var buyerCompanyID: Int?
    public var product: String
    public var quantity: Int
    public var offered: Double
    public var counter: Double?
    public var deliveryWeeks: Int
    public var receivedWeek: Int
    public var dueWeek: Int?
    public var allocated: Int
    public var status: DeskStatus
    public var managedWeek: Int?

    public var unitPrice: Double { counter ?? offered }
    public var isPending: Bool { status == .open }

    public func managerDecision(week: Int) -> Bool { managedWeek.map { week - $0 <= 1 } ?? false }

    public init(id: String, buyerKey: String, buyerName: String, buyerCompanyID: Int? = nil, product: String, quantity: Int, offered: Double, counter: Double? = nil,
                deliveryWeeks: Int, receivedWeek: Int, dueWeek: Int? = nil, allocated: Int = 0, status: DeskStatus = .open, managedWeek: Int? = nil) {
        self.id = id; self.buyerKey = buyerKey; self.buyerName = buyerName; self.buyerCompanyID = buyerCompanyID; self.product = product; self.quantity = quantity
        self.offered = offered; self.counter = counter; self.deliveryWeeks = deliveryWeeks; self.receivedWeek = receivedWeek; self.dueWeek = dueWeek
        self.allocated = allocated; self.status = status; self.managedWeek = managedWeek
    }

    init(json j: JSONValue) {
        self.init(id: j["id"].string, buyerKey: j["bk"].string, buyerName: j["bn"].string, buyerCompanyID: j["bc"].isNull ? nil : j["bc"].int, product: j["p"].string,
                  quantity: j["q"].int, offered: j["o"].double, counter: j["c"].isNull ? nil : j["c"].double, deliveryWeeks: j["dw"].int, receivedWeek: j["rw"].int,
                  dueWeek: j["due"].isNull ? nil : j["due"].int, allocated: j["al"].int, status: DeskStatus(rawValue: j["st"].string) ?? .open, managedWeek: j["mw"].isNull ? nil : j["mw"].int)
    }

    var json: JSONValue {
        .object(["id": .string(id), "bk": .string(buyerKey), "bn": .string(buyerName), "bc": buyerCompanyID.map { .number(Double($0)) } ?? .null, "p": .string(product),
                 "q": .number(Double(quantity)), "o": .number(offered), "c": counter.map { .number($0) } ?? .null, "dw": .number(Double(deliveryWeeks)),
                 "rw": .number(Double(receivedWeek)), "due": dueWeek.map { .number(Double($0)) } ?? .null, "al": .number(Double(allocated)), "st": .string(status.rawValue), "mw": managedWeek.map { .number(Double($0)) } ?? .null])
    }
}

public struct DeskRules: Equatable, Sendable {
    public static let shareRange: ClosedRange<Double> = 0.1...1
    public static let floorRange: ClosedRange<Double> = 0.5...1.5
    public static let priorityAllowance = 0.95

    public var minPriceShare: Double
    public var priorityBuyers: [String]
    public var maxBuyerShare: Double

    public init(minPriceShare: Double = 0.9, priorityBuyers: [String] = [], maxBuyerShare: Double = 1) {
        self.minPriceShare = min(Self.floorRange.upperBound, max(Self.floorRange.lowerBound, minPriceShare))
        self.priorityBuyers = priorityBuyers
        self.maxBuyerShare = min(Self.shareRange.upperBound, max(Self.shareRange.lowerBound, maxBuyerShare))
    }

    init(json j: JSONValue) {
        self.init(minPriceShare: j["f"].isNull ? 0.9 : j["f"].double, priorityBuyers: j["pr"].array.map { $0.string }, maxBuyerShare: j["ms"].isNull ? 1 : j["ms"].double)
    }

    var json: JSONValue {
        .object(["f": .number(minPriceShare), "pr": .array(priorityBuyers.map { .string($0) }), "ms": .number(maxBuyerShare)])
    }
}

public enum DeskAnswer: Equatable, Sendable {
    case accept, decline
    case counter(Double)
}

public struct DeskProduct: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var listPrice: Double?
    public var referencePrice: Double
    public var stock: Int
    public var weeklyOutput: Int
    public var storagePerWeek: Double
    public var spoils: Bool
    public var weeksOfStock: Double { weeklyOutput > 0 ? Double(stock) / Double(weeklyOutput) : 0 }
}

public enum SalesDesk {
    public static let maxWeeklyUnits = 500
    public static let stockWeeksCap = 12
    public static let storageRate = 0.004
    public static let spoilRate = 0.15
    public static let requestWeeks = 2
    public static let priceBand: ClosedRange<Double> = 0.5...2
    public static let action = "deskreq"
    static let key = "desk"

    public static func eligible(_ co: Company, _ bd: Trade) -> Bool {
        co.status == .open && SupplyMarketCatalogue.canSupply(tradeID: bd.id)
    }

    public static func lines(_ bd: Trade) -> [SupplyMarketCatalogue.Line] { SupplyMarketCatalogue.supplyableLines(tradeID: bd.id) }

    public static func referencePrice(_ co: Company, _ w: World) -> Double {
        SupplyNeed.unitValue(costIndex: w.country(co).costIndex)
    }

    public static func weeklyOutput(_ co: Company, _ bd: Trade, _ w: World) -> Int {
        let n = max(1, lines(bd).count)
        return min(maxWeeklyUnits, SupplyNeed.units(weekly: co.lastWeekRevenue * 0.5 / Double(n), costIndex: w.country(co).costIndex))
    }

    static func desk(_ s: GameState, _ companyID: Int) -> JSONValue { s.rest[key]?[String(companyID)] ?? .object([:]) }

    static func save(_ s: inout GameState, _ companyID: Int, _ d: JSONValue) {
        var all = s.rest[key] ?? .object([:])
        all[String(companyID)] = d
        s.rest[key] = all
    }

    public static func listPrice(_ s: GameState, companyID: Int, product: String) -> Double? {
        let p = desk(s, companyID)["prices"][product]
        return p.isNull ? nil : p.double
    }

    public static func listedProducts(_ s: GameState, companyID: Int) -> [String] {
        desk(s, companyID)["prices"].object.keys.sorted()
    }

    public static func stock(_ s: GameState, companyID: Int, product: String) -> Int { desk(s, companyID)["stock"][product].int }

    public static func rules(_ s: GameState, companyID: Int) -> DeskRules {
        let j = desk(s, companyID)["rules"]
        return j.isNull ? DeskRules() : DeskRules(json: j)
    }

    public static func requests(_ s: GameState, companyID: Int) -> [DeskRequest] {
        desk(s, companyID)["reqs"].array.map { DeskRequest(json: $0) }
    }

    static func saveRequests(_ s: inout GameState, _ companyID: Int, _ list: [DeskRequest]) {
        var d = desk(s, companyID)
        d["reqs"] = .array(list.map { $0.json })
        save(&s, companyID, d)
        closeAnswered(&s, companyID, list)
    }

    static func closeAnswered(_ s: inout GameState, _ companyID: Int, _ list: [DeskRequest]) {
        for k in s.inbox.indices where s.inbox[k].actionID == action && s.inbox[k].companyID == companyID && s.inbox[k].status == "open" {
            let id = s.inbox[k].value("data")["req"].string
            if let r = list.first(where: { $0.id == id }), r.status == .open { continue }
            s.inbox[k].status = "done"
        }
    }

    public static func announce(_ s: inout GameState, companyID: Int, requestID: String, data: GameData) {
        guard let co = s.company(companyID), let bd = data.catalog[co.type],
              let r = requests(s, companyID: companyID).first(where: { $0.id == requestID && $0.status == .open }) else { return }
        let listed = listPrice(s, companyID: companyID, product: r.product) ?? r.offered
        let cur = World(state: s, data: data).currency(co)
        let name = lines(bd).first { $0.id == r.product }?.name ?? r.product
        let below = r.offered < listed
        var options: [JSONValue] = [.option("Accept", "Deliver in \(r.deliveryWeeks) weeks at their price.")]
        if below { options.append(.option("Counter at \(cur.short(listed))", "Ask for your list price.")) }
        options.append(.option("Decline", "Turn the order down."))
        s.addMessage(kind: "ask", from: r.buyerName, title: "Offer for \(r.quantity) \(name) at \(co.name)",
                     body: "\(r.buyerName) offers \(cur.short(r.offered)) a unit. Your list price is \(cur.short(listed)).",
                     companyID: companyID, tone: "n", status: "open", options: options, action: action,
                     data: .object(["req": .string(r.id), "c": .bool(below)]), expiresWeek: s.week + requestWeeks)
    }

    public static func answer(_ s: inout GameState, message m: Message, option: Int) {
        let d = m.value("data")
        let id = d["req"].string
        let counters = d["c"].bool
        switch (counters, option) {
        case (_, 0): accept(&s, companyID: m.companyID, requestID: id)
        case (true, 1):
            if let r = requests(s, companyID: m.companyID).first(where: { $0.id == id }), let listed = listPrice(s, companyID: m.companyID, product: r.product) {
                counter(&s, companyID: m.companyID, requestID: id, price: listed)
            }
        default: decline(&s, companyID: m.companyID, requestID: id)
        }
    }

    public static func managerID(_ s: GameState, companyID: Int) -> Int? {
        let j = desk(s, companyID)["mgr"]
        guard !j.isNull, let p = s.people[j.int], p.employerID == companyID else { return nil }
        return p.id
    }

    @discardableResult
    public static func setPrice(_ s: inout GameState, companyID: Int, product: String, price: Double, data: GameData) -> String? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], eligible(co, bd) else { return "This company has nothing to list." }
        guard lines(bd).contains(where: { $0.id == product }) else { return "This company does not make that." }
        guard price.isFinite, price > 0 else { return "Enter a price." }
        let ref = referencePrice(co, World(state: s, data: data))
        guard price >= ref * priceBand.lowerBound, price <= ref * priceBand.upperBound else { return "Keep the price within half to double the market price." }
        var d = desk(s, companyID)
        d["prices"][product] = .number(price.rounded())
        save(&s, companyID, d)
        return nil
    }

    public static func removePrice(_ s: inout GameState, companyID: Int, product: String) {
        var d = desk(s, companyID)
        var p = d["prices"].object
        p.removeValue(forKey: product)
        d["prices"] = .object(p)
        save(&s, companyID, d)
    }

    @discardableResult
    public static func setRules(_ s: inout GameState, companyID: Int, rules: DeskRules) -> String? {
        guard s.company(companyID) != nil else { return "That company no longer exists." }
        var d = desk(s, companyID)
        d["rules"] = rules.json
        save(&s, companyID, d)
        return nil
    }

    @discardableResult
    public static func setManager(_ s: inout GameState, companyID: Int, personID: Int?) -> String? {
        guard s.company(companyID) != nil else { return "That company no longer exists." }
        var d = desk(s, companyID)
        if let personID {
            guard let p = s.people[personID], p.employerID == companyID else { return "Hire this person into the company first." }
            d["mgr"] = .number(Double(personID))
        } else {
            d["mgr"] = .null
        }
        save(&s, companyID, d)
        return nil
    }

    @discardableResult
    public static func receive(_ s: inout GameState, companyID: Int, buyerKey: String, buyerName: String, buyerCompanyID: Int? = nil, product: String, quantity: Int,
                               price: Double, deliveryWeeks: Int, requestID: String? = nil) -> String? {
        guard s.company(companyID) != nil, listPrice(s, companyID: companyID, product: product) != nil else { return nil }
        guard quantity > 0, price.isFinite, price > 0, deliveryWeeks >= 1 else { return nil }
        var d = desk(s, companyID)
        let seq = d["seq"].int + 1
        d["seq"] = .number(Double(seq))
        save(&s, companyID, d)
        let id = requestID ?? "\(companyID)-\(seq)"
        var list = requests(s, companyID: companyID)
        guard !list.contains(where: { $0.id == id }) else { return nil }
        list.append(DeskRequest(id: id, buyerKey: buyerKey, buyerName: buyerName, buyerCompanyID: buyerCompanyID, product: product, quantity: quantity, offered: price,
                                deliveryWeeks: deliveryWeeks, receivedWeek: s.week))
        saveRequests(&s, companyID, list)
        return id
    }

    static func buyerCanPay(_ s: GameState, _ r: DeskRequest, price: Double) -> Bool {
        guard let b = r.buyerCompanyID else { return true }
        guard let co = s.company(b) else { return false }
        return co.cash >= price * Double(r.quantity)
    }

    @discardableResult
    public static func accept(_ s: inout GameState, companyID: Int, requestID: String) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }), list[i].status == .open || (list[i].status == .declined && list[i].managerDecision(week: s.week)) else { return "That request is closed." }
        guard buyerCanPay(s, list[i], price: list[i].offered) else {
            list[i].status = .declined
            saveRequests(&s, companyID, list)
            return "\(list[i].buyerName) cannot pay that now."
        }
        list[i].status = .accepted
        list[i].dueWeek = s.week + list[i].deliveryWeeks
        saveRequests(&s, companyID, list)
        reallocate(&s, companyID: companyID)
        return nil
    }

    @discardableResult
    public static func decline(_ s: inout GameState, companyID: Int, requestID: String) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }), list[i].status == .open || list[i].status == .countered || (list[i].status == .accepted && list[i].managerDecision(week: s.week)) else { return "That request is closed." }
        list[i].status = .declined
        list[i].allocated = 0
        saveRequests(&s, companyID, list)
        return nil
    }

    @discardableResult
    public static func counter(_ s: inout GameState, companyID: Int, requestID: String, price: Double) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }), list[i].status == .open else { return "That request is closed." }
        guard let listed = listPrice(s, companyID: companyID, product: list[i].product), price.isFinite, price > 0,
              price >= listed * priceBand.lowerBound, price <= listed * priceBand.upperBound else { return "Keep the price within half to double your list price." }
        list[i].counter = price.rounded()
        list[i].status = .countered
        list[i].receivedWeek = s.week
        saveRequests(&s, companyID, list)
        return nil
    }

    @discardableResult
    public static func answerCounter(_ s: inout GameState, companyID: Int, requestID: String, accept: Bool) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }), list[i].status == .countered, let c = list[i].counter else { return "There is no counter to answer." }
        guard accept else {
            list[i].status = .declined
            saveRequests(&s, companyID, list)
            return nil
        }
        guard buyerCanPay(s, list[i], price: c) else {
            list[i].status = .declined
            saveRequests(&s, companyID, list)
            return "\(list[i].buyerName) cannot pay that now."
        }
        list[i].status = .accepted
        list[i].dueWeek = s.week + list[i].deliveryWeeks
        saveRequests(&s, companyID, list)
        reallocate(&s, companyID: companyID)
        return nil
    }

    public static func managerAnswer(_ r: DeskRequest, listPrice: Double, rules: DeskRules) -> DeskAnswer {
        let floor = listPrice * rules.minPriceShare
        let allowance = rules.priorityBuyers.contains(r.buyerKey) ? DeskRules.priorityAllowance : 1
        let needed = floor * allowance
        if r.offered >= needed { return .accept }
        if r.offered >= needed * 0.85 { return .counter(needed.rounded(.up)) }
        return .decline
    }

    public static func allocate(_ requests: [DeskRequest], stock: Int, rules: DeskRules) -> [String: Int] {
        let live = requests.filter { $0.status == .accepted }
        var out: [String: Int] = [:]
        let demand = live.reduce(0) { $0 + $1.quantity }
        guard stock > 0 else { return Dictionary(uniqueKeysWithValues: live.map { ($0.id, 0) }) }
        if demand <= stock { return Dictionary(uniqueKeysWithValues: live.map { ($0.id, $0.quantity) }) }
        let rank: (DeskRequest) -> Int = { r in rules.priorityBuyers.firstIndex(of: r.buyerKey) ?? Int.max }
        let order = live.sorted { a, b in
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            if a.unitPrice != b.unitPrice { return a.unitPrice > b.unitPrice }
            if a.receivedWeek != b.receivedWeek { return a.receivedWeek < b.receivedWeek }
            return a.id < b.id
        }
        let cap = max(1, Int((Double(stock) * rules.maxBuyerShare).rounded(.down)))
        var left = stock
        var perBuyer: [String: Int] = [:]
        for r in order {
            let room = max(0, cap - perBuyer[r.buyerKey, default: 0])
            let give = min(r.quantity, left, room)
            out[r.id] = give
            perBuyer[r.buyerKey, default: 0] += give
            left -= give
        }
        return out
    }

    public static func reallocate(_ s: inout GameState, companyID: Int) {
        var list = requests(s, companyID: companyID)
        let rules = rules(s, companyID: companyID)
        for product in Set(list.filter { $0.status == .accepted }.map { $0.product }) {
            let given = allocate(list.filter { $0.product == product }, stock: stock(s, companyID: companyID, product: product), rules: rules)
            for i in list.indices where list[i].product == product && list[i].status == .accepted { list[i].allocated = given[list[i].id] ?? 0 }
        }
        saveRequests(&s, companyID, list)
    }

    static func addStock(_ s: inout GameState, _ companyID: Int, _ product: String, _ units: Int) {
        var d = desk(s, companyID)
        d["stock"][product] = .number(Double(max(0, stock(s, companyID: companyID, product: product) + units)))
        save(&s, companyID, d)
    }

    static func deliver(_ s: inout GameState, companyID: Int, _ r: DeskRequest, data: GameData) -> DeskStatus {
        let units = min(r.allocated, stock(s, companyID: companyID, product: r.product))
        guard units > 0, let seller = s.company(companyID) else { return .short }
        let total = r.unitPrice * Double(units)
        if let b = r.buyerCompanyID {
            guard let buyer = s.company(b), buyer.cash >= total else { return .short }
            Payments.companyPays(&s, companyID: b, amount: total, category: nil, label: "\(r.product) from \(seller.name)")
            if let bi = s.companyIndex(b) { s.companies[bi].inventory += total }
            Payments.companyReceives(&s, companyID: companyID, amount: total, category: "rev", label: "Sale to \(buyer.name)")
            Payments.companyPays(&s, companyID: companyID, amount: total * IntercompanySupply.varRatio(seller, data: data), category: "cogs")
        }
        addStock(&s, companyID, r.product, -units)
        return .delivered
    }

    public static func weekly(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        let companyID = s.companies[i].id
        let listed = listedProducts(s, companyID: companyID)
        guard !listed.isEmpty, eligible(s.companies[i], bd) else { return }
        let w = World(state: s, data: data)
        let output = weeklyOutput(s.companies[i], bd, w)
        let ratio = IntercompanySupply.varRatio(s.companies[i], data: data)
        var lost = 0.0
        for product in listed {
            let price = listPrice(s, companyID: companyID, product: product) ?? 0
            var held = stock(s, companyID: companyID, product: product) + output
            if bd.hasTrait("perish") {
                let spoiled = Int((Double(held) * spoilRate).rounded(.up))
                held -= spoiled
                lost += Double(spoiled) * price * ratio
            }
            held = min(held, output * stockWeeksCap)
            var d = desk(s, companyID)
            d["stock"][product] = .number(Double(held))
            save(&s, companyID, d)
            let storage = Double(held) * price * storageRate
            Payments.companyPays(&s, companyID: companyID, amount: storage, category: "oth", label: "Storage of unsold stock")
        }
        if lost > 0 { s.companies[i].books.add("loss", lost) }
        var list = requests(s, companyID: companyID)
        let rules = rules(s, companyID: companyID)
        if managerID(s, companyID: companyID) != nil {
            for k in list.indices where list[k].status == .open {
                guard let listed = listPrice(s, companyID: companyID, product: list[k].product) else { continue }
                list[k].managedWeek = s.week
                switch managerAnswer(list[k], listPrice: listed, rules: rules) {
                case .accept:
                    if buyerCanPay(s, list[k], price: list[k].offered) {
                        list[k].status = .accepted
                        list[k].dueWeek = s.week + list[k].deliveryWeeks
                    } else {
                        list[k].status = .declined
                    }
                case .decline: list[k].status = .declined
                case .counter(let p):
                    list[k].counter = p
                    list[k].status = .countered
                    list[k].receivedWeek = s.week
                }
            }
        }
        for k in list.indices where (list[k].status == .open || list[k].status == .countered) && s.week - list[k].receivedWeek >= requestWeeks { list[k].status = .lapsed }
        saveRequests(&s, companyID, list)
        reallocate(&s, companyID: companyID)
        let due = requests(s, companyID: companyID).filter { $0.status == .accepted && ($0.dueWeek ?? Int.max) <= s.week }
        for r in due {
            var current = requests(s, companyID: companyID)
            guard let k = current.firstIndex(where: { $0.id == r.id }) else { continue }
            let result = deliver(&s, companyID: companyID, current[k], data: data)
            current = requests(s, companyID: companyID)
            if let k2 = current.firstIndex(where: { $0.id == r.id }) { current[k2].status = result }
            saveRequests(&s, companyID, current)
            reallocate(&s, companyID: companyID)
        }
        saveRequests(&s, companyID, requests(s, companyID: companyID).filter { $0.status == .open || $0.status == .countered || $0.status == .accepted || s.week - $0.receivedWeek <= 8 })
    }

    public static func products(_ s: GameState, companyID: Int, data: GameData) -> [DeskProduct] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], eligible(co, bd) else { return [] }
        let w = World(state: s, data: data)
        let ref = referencePrice(co, w)
        let output = weeklyOutput(co, bd, w)
        return lines(bd).map { l in
            let price = listPrice(s, companyID: companyID, product: l.id)
            let held = stock(s, companyID: companyID, product: l.id)
            return DeskProduct(id: l.id, name: l.name, listPrice: price, referencePrice: ref, stock: held, weeklyOutput: output,
                               storagePerWeek: Double(held) * (price ?? ref) * storageRate, spoils: bd.hasTrait("perish"))
        }
    }
}
