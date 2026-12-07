import Foundation
import GameCore
import Countries
import Finance

public enum DeskStatus: String, Sendable {
    case open, accepted, declined, lapsed, ended
}

public enum DeskKind: String, Sendable {
    case supply, volume, account
}

public struct DeskIncoming: Equatable, Sendable {
    public var id: String?
    public var kind: DeskKind
    public var buyerKey: String
    public var buyerName: String
    public var buyerCompanyID: Int?
    public var buyerIsPlayer: Bool
    public var product: String
    public var quantity: Int
    public var price: Double
    public var units: Double
    public var discount: Double
    public var weeks: Int
    public var paymentWeeks: Int
    public var reliability: Double
    public var share: Double
    public var tradeID: String
    public var generosity: SupplyGenerosity
    public var buyerPersonID: String
    public var buyerPerson: String

    public init(id: String? = nil, kind: DeskKind = .supply, buyerKey: String, buyerName: String, buyerCompanyID: Int? = nil, buyerIsPlayer: Bool = true, product: String = "",
                quantity: Int = 0, price: Double = 0, units: Double = 0, discount: Double = 0, weeks: Int = 0, paymentWeeks: Int = 0,
                reliability: Double = 0.8, share: Double = 0, tradeID: String = "", generosity: SupplyGenerosity = .normal, buyerPersonID: String = "", buyerPerson: String = "") {
        self.id = id; self.kind = kind; self.buyerKey = buyerKey; self.buyerName = buyerName; self.buyerCompanyID = buyerCompanyID; self.buyerIsPlayer = buyerIsPlayer
        self.product = product; self.quantity = quantity; self.price = price; self.units = units; self.discount = discount
        self.weeks = weeks; self.paymentWeeks = paymentWeeks; self.reliability = reliability; self.share = share; self.tradeID = tradeID; self.generosity = generosity
        self.buyerPersonID = buyerPersonID; self.buyerPerson = buyerPerson
    }

    public func persona(_ country: Country) -> Persona {
        Personas.player(id: buyerPersonID, name: buyerPerson, company: buyerName, seed: "desk:" + buyerKey, country: country, trade: "Buyer")
    }
}

public enum DeskReply: String, Equatable, Sendable {
    case accept, decline, take, refuse, end

    var word: String { rawValue }
}

public struct DeskReplyItem: Equatable, Sendable {
    public var requestID: String
    public var reply: DeskReply
    public var key: String { requestID + ":" + reply.word }
}

public struct DeskRequest: Identifiable, Equatable, Sendable {
    public var id: String
    public var buyerKey: String
    public var buyerName: String
    public var buyerCompanyID: Int?
    public var product: String
    public var quantity: Int
    public var offered: Double
    public var generosity: SupplyGenerosity
    public var receivedWeek: Int
    public var startWeek: Int?
    public var endWeek: Int?
    public var status: DeskStatus
    public var managedWeek: Int?
    public var remote: Bool
    public var buyerPersonID: String = ""
    public var buyerPerson: String = ""

    public func persona(_ country: Country) -> Persona {
        Personas.player(id: buyerPersonID, name: buyerPerson, company: buyerName, seed: "desk:" + buyerKey, country: country, trade: "Buyer")
    }

    public var unitPrice: Double { offered }
    public var isPending: Bool { status == .open }

    public func managerDecision(week: Int) -> Bool { managedWeek.map { week - $0 <= 1 } ?? false }

    public func running(in week: Int) -> Bool {
        status == .accepted && (startWeek ?? receivedWeek) <= week && (endWeek ?? Int.max) > week
    }

    public init(id: String, buyerKey: String, buyerName: String, buyerCompanyID: Int? = nil, product: String, quantity: Int, offered: Double, generosity: SupplyGenerosity = .normal,
                receivedWeek: Int, startWeek: Int? = nil, endWeek: Int? = nil, status: DeskStatus = .open, managedWeek: Int? = nil, remote: Bool = false) {
        self.id = id; self.buyerKey = buyerKey; self.buyerName = buyerName; self.buyerCompanyID = buyerCompanyID; self.product = product; self.quantity = quantity
        self.offered = offered; self.generosity = generosity; self.receivedWeek = receivedWeek; self.startWeek = startWeek; self.endWeek = endWeek
        self.status = status; self.managedWeek = managedWeek; self.remote = remote
    }

    init(json j: JSONValue) {
        self.init(id: j["id"].string, buyerKey: j["bk"].string, buyerName: j["bn"].string, buyerCompanyID: j["bc"].isNull ? nil : j["bc"].int, product: j["p"].string,
                  quantity: j["q"].int, offered: j["o"].double, generosity: SupplyGenerosity.of(j["gn"].string), receivedWeek: j["rw"].int,
                  startWeek: j["sw"].isNull ? nil : j["sw"].int, endWeek: j["end"].isNull ? nil : j["end"].int, status: DeskStatus(rawValue: j["st"].string) ?? .lapsed,
                  managedWeek: j["mw"].isNull ? nil : j["mw"].int, remote: j["rm"].bool)
        buyerPersonID = j["pi"].string
        buyerPerson = j["pn"].string
    }

    var json: JSONValue {
        .object(["id": .string(id), "bk": .string(buyerKey), "bn": .string(buyerName), "bc": buyerCompanyID.map { .number(Double($0)) } ?? .null, "p": .string(product),
                 "q": .number(Double(quantity)), "o": .number(offered), "gn": .string(generosity.rawValue), "rw": .number(Double(receivedWeek)),
                 "sw": startWeek.map { .number(Double($0)) } ?? .null, "end": endWeek.map { .number(Double($0)) } ?? .null, "st": .string(status.rawValue),
                 "mw": managedWeek.map { .number(Double($0)) } ?? .null, "rm": .bool(remote), "pi": .string(buyerPersonID), "pn": .string(buyerPerson)])
    }
}

public struct DeskRules: Equatable, Sendable {
    public static let shareRange: ClosedRange<Double> = 0.1...1

    public var priorityBuyers: [String]
    public var maxBuyerShare: Double

    public init(priorityBuyers: [String] = [], maxBuyerShare: Double = 1) {
        self.priorityBuyers = priorityBuyers
        self.maxBuyerShare = min(Self.shareRange.upperBound, max(Self.shareRange.lowerBound, maxBuyerShare))
    }

    init(json j: JSONValue) {
        self.init(priorityBuyers: j["pr"].array.map { $0.string }, maxBuyerShare: j["ms"].isNull ? 1 : j["ms"].double)
    }

    var json: JSONValue {
        .object(["pr": .array(priorityBuyers.map { .string($0) }), "ms": .number(maxBuyerShare)])
    }
}

public enum DeskAnswer: Equatable, Sendable {
    case accept, decline
}

public struct DeskProduct: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var listPrice: Double?
    public var referencePrice: Double
    public var weeklyOutput: Int
    public var madeLastWeek: Int
    public var committed: Int
    public var soldLastWeek: Int
    public var soldUnitPrice: Double?
    public var free: Int { max(0, weeklyOutput - committed) }
}

public enum SalesDesk {
    public static let maxWeeklyUnits = 500
    public static let requestWeeks = 2
    public static let priceBand: ClosedRange<Double> = 0.5...2
    public static let action = "deskreq"
    public static let counterAction = "deskctr"
    static let key = "desk"
    static let repliesKey = "dskq"

    public static func eligible(_ co: Company, _ bd: Trade) -> Bool {
        co.status == .open && SupplyMarketCatalogue.canSupply(tradeID: bd.id)
    }

    public static func lines(_ bd: Trade) -> [SupplyMarketCatalogue.Line] { SupplyMarketCatalogue.supplyableLines(tradeID: bd.id) }

    public static func referencePrice(_ co: Company, _ w: World) -> Double {
        SupplyNeed.unitValue(costIndex: w.country(co).costIndex)
    }

    public static func weeklyOutput(_ co: Company, _ bd: Trade, _ w: World) -> Int { units(co, bd, w, basis: co.lastWeek.capacity) }

    public static func madeLastWeek(_ co: Company, _ bd: Trade, _ w: World) -> Int { units(co, bd, w, basis: co.lastWeek.units) }

    static func units(_ co: Company, _ bd: Trade, _ w: World, basis: Double) -> Int {
        let n = max(1, lines(bd).count)
        let produced = basis * 0.5 * Pricing.ticket(co, bd, w) / Double(n)
        return min(maxWeeklyUnits, SupplyNeed.units(weekly: produced, costIndex: w.country(co).costIndex))
    }

    public static func soldLastWeek(_ s: GameState, companyID: Int, product: String) -> (units: Int, unitPrice: Double?) {
        let last = s.week - 1
        let active = requests(s, companyID: companyID).filter { $0.product == product && $0.running(in: last) }
        let units = active.reduce(0) { $0 + $1.quantity }
        guard units > 0 else { return (0, nil) }
        return (units, active.reduce(0) { $0 + $1.unitPrice * Double($1.quantity) } / Double(units))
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

    public static func committed(_ s: GameState, companyID: Int, product: String) -> Int {
        requests(s, companyID: companyID)
            .filter { $0.status == .accepted && $0.product == product && ($0.endWeek ?? Int.max) > s.week }
            .reduce(0) { $0 + $1.quantity }
    }

    public static func room(_ s: GameState, companyID: Int, product: String, data: GameData) -> Int {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], eligible(co, bd) else { return 0 }
        return max(0, weeklyOutput(co, bd, World(state: s, data: data)) - committed(s, companyID: companyID, product: product))
    }

    public static func announce(_ s: inout GameState, companyID: Int, requestID: String, data: GameData) {
        guard let co = s.company(companyID), let bd = data.catalog[co.type],
              let r = requests(s, companyID: companyID).first(where: { $0.id == requestID && $0.status == .open }) else { return }
        let cur = World(state: s, data: data).currency(co)
        let name = lines(bd).first { $0.id == r.product }?.name.lowercased() ?? r.product
        let buyer = r.persona(World(state: s, data: data).country(co))
        s.addMessage(kind: "ask", from: buyer.name, title: askLine(r, name: name),
                     body: "\(buyer.name) from \(buyer.company) asks \(co.name) for about \(r.quantity) a week at your price, \(cur.short(r.offered)) a unit, \(r.generosity.title) orders, no end date. Either side can end it later.",
                     companyID: companyID, tone: "n", status: "open",
                     options: [.option("Accept", "Supply about \(r.quantity) a week at your price."), .option("Decline", "Turn the request down.")], action: action,
                     data: .object(["req": .string(r.id), "pid": .string(buyer.id)]), expiresWeek: s.week + requestWeeks)
    }

    public static func askLine(_ r: DeskRequest, name: String) -> String {
        "\(r.buyerName) asks you for about \(r.quantity) \(name) a week at your price, \(r.generosity.title) orders"
    }

    public static func answer(_ s: inout GameState, message m: Message, option: Int, data: GameData) {
        let id = m.value("data")["req"].string
        if option == 0 { accept(&s, companyID: m.companyID, requestID: id, data: data) } else { decline(&s, companyID: m.companyID, requestID: id) }
    }

    static func send(_ s: inout GameState, _ r: DeskRequest, _ reply: DeskReply) {
        if r.remote { send(&s, requestID: r.id, reply) }
    }

    static func send(_ s: inout GameState, requestID: String, _ reply: DeskReply) {
        guard !requestID.isEmpty else { return }
        let item = DeskReplyItem(requestID: requestID, reply: reply)
        var list = (s.rest[repliesKey]?.array ?? []).filter { $0["id"].string + ":" + $0["v"].string != item.key }
        list.append(.object(["id": .string(requestID), "v": .string(reply.word)]))
        s.rest[repliesKey] = .array(list)
    }

    static func noteAnswer(_ s: inout GameState, requestID: String, accepted: Bool) {
        send(&s, requestID: requestID, accepted ? .accept : .decline)
    }

    public static func replies(_ s: GameState) -> [DeskReplyItem] {
        (s.rest[repliesKey]?.array ?? []).compactMap { j in DeskReply(rawValue: j["v"].string).map { DeskReplyItem(requestID: j["id"].string, reply: $0) } }
    }

    public static func clearReplies(_ s: inout GameState, keys: Set<String>) {
        let left = (s.rest[repliesKey]?.array ?? []).filter { !keys.contains($0["id"].string + ":" + $0["v"].string) }
        s.rest[repliesKey] = left.isEmpty ? nil : .array(left)
    }

    @discardableResult
    public static func receiveCounter(_ s: inout GameState, companyID: Int, requestID: String, seller: String, product: String, quantity: Int, price: Double, data: GameData) -> Bool {
        guard let co = s.company(companyID), co.status.isLive, !requestID.isEmpty, quantity > 0, price.isFinite, price > 0,
              !s.inbox.contains(where: { $0.actionID == counterAction && $0.value("data")["req"].string == requestID }) else { return false }
        let cur = World(state: s, data: data).currency(co)
        s.addMessage(kind: "ask", from: seller, title: "\(seller) counters your offer",
                     body: "\(seller) asks \(cur.short(price)) a unit for \(quantity) \(product) a week.",
                     companyID: companyID, tone: "n", status: "open",
                     options: [.option("Accept", "Buy at their price."), .option("Decline", "Drop the offer.")], action: counterAction,
                     data: .object(["req": .string(requestID)]), expiresWeek: s.week + requestWeeks)
        return true
    }

    public static func answerCounterOffer(_ s: inout GameState, message m: Message, option: Int) {
        send(&s, requestID: m.value("data")["req"].string, option == 0 ? .take : .refuse)
    }

    @discardableResult
    public static func close(_ s: inout GameState, companyID: Int, requestID: String) -> Bool {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }), list[i].status == .open else { return false }
        list[i].status = .declined
        saveRequests(&s, companyID, list)
        return true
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
        var list = requests(s, companyID: companyID)
        for k in list.indices where list[k].product == product && (list[k].status == .accepted || list[k].status == .open) { list[k].offered = price.rounded() }
        saveRequests(&s, companyID, list)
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
    public static func receive(_ s: inout GameState, companyID: Int, request r: DeskIncoming, data: GameData) -> String? {
        switch r.kind {
        case .supply:
            guard let id = receiveSupply(&s, companyID: companyID, r) else { return nil }
            announce(&s, companyID: companyID, requestID: id, data: data)
            return id
        case .volume:
            return SalesChannel.receiveOrderRequest(&s, companyID: companyID, request: r, data: data) ? r.id ?? "" : nil
        case .account:
            return KeyAccounts.receive(&s, companyID: companyID, request: r, data: data) ? r.id ?? "" : nil
        }
    }

    static func receiveSupply(_ s: inout GameState, companyID: Int, _ r: DeskIncoming) -> String? {
        guard s.company(companyID) != nil, let listed = listPrice(s, companyID: companyID, product: r.product) else { return nil }
        guard r.quantity > 0 else { return nil }
        var d = desk(s, companyID)
        let seq = d["seq"].int + 1
        d["seq"] = .number(Double(seq))
        save(&s, companyID, d)
        let id = r.id ?? "\(companyID)-\(seq)"
        var list = requests(s, companyID: companyID)
        guard !list.contains(where: { $0.id == id }) else { return nil }
        var made = DeskRequest(id: id, buyerKey: r.buyerKey, buyerName: r.buyerName, buyerCompanyID: r.buyerCompanyID, product: r.product, quantity: r.quantity, offered: listed,
                               generosity: r.generosity, receivedWeek: s.week, remote: r.id != nil)
        made.buyerPersonID = r.buyerPersonID
        made.buyerPerson = r.buyerPerson
        list.append(made)
        saveRequests(&s, companyID, list)
        return id
    }

    @discardableResult
    public static func accept(_ s: inout GameState, companyID: Int, requestID: String, data: GameData) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }),
              list[i].status == .open || (list[i].status == .declined && !list[i].remote && list[i].managerDecision(week: s.week)) else { return "That offer is closed." }
        guard list[i].quantity <= room(s, companyID: companyID, product: list[i].product, data: data) else { return "There is no room for that many units a week." }
        list[i].status = .accepted
        list[i].startWeek = s.week
        list[i].endWeek = nil
        saveRequests(&s, companyID, list)
        send(&s, list[i], .accept)
        return nil
    }

    @discardableResult
    public static func decline(_ s: inout GameState, companyID: Int, requestID: String) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }),
              list[i].status == .open || (list[i].status == .accepted && !list[i].remote && list[i].managerDecision(week: s.week)) else { return "That offer is closed." }
        list[i].status = .declined
        saveRequests(&s, companyID, list)
        send(&s, list[i], .decline)
        return nil
    }

    @discardableResult
    public static func end(_ s: inout GameState, companyID: Int, requestID: String) -> String? {
        var list = requests(s, companyID: companyID)
        guard let i = list.firstIndex(where: { $0.id == requestID }), list[i].status == .accepted, list[i].endWeek == nil else { return "That supply is not running." }
        list[i].status = .ended
        list[i].endWeek = s.week
        saveRequests(&s, companyID, list)
        send(&s, list[i], .end)
        s.note("\(s.company(companyID)?.name ?? "The company") stopped supplying \(list[i].buyerName).", tone: "n", companyID: companyID)
        return nil
    }

    public static func managerAnswer(_ r: DeskRequest, room: Int) -> DeskAnswer {
        r.quantity <= room ? .accept : .decline
    }

    public static func weekly(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        let companyID = s.companies[i].id
        guard eligible(s.companies[i], bd) else { return }
        var list = requests(s, companyID: companyID)
        guard !list.isEmpty else { return }
        if managerID(s, companyID: companyID) != nil {
            for k in list.indices where list[k].status == .open {
                guard listPrice(s, companyID: companyID, product: list[k].product) != nil else { continue }
                list[k].managedWeek = s.week
                let free = room(s, companyID: companyID, product: list[k].product, data: data)
                let held = list.filter { $0.status == .accepted && $0.product == list[k].product && $0.managedWeek == s.week }.reduce(0) { $0 + $1.quantity }
                switch managerAnswer(list[k], room: max(0, free - held)) {
                case .accept:
                    list[k].status = .accepted
                    list[k].startWeek = s.week
                    list[k].endWeek = nil
                    send(&s, list[k], .accept)
                case .decline:
                    list[k].status = .declined
                    send(&s, list[k], .decline)
                }
            }
        }
        for k in list.indices where list[k].status == .open && s.week - list[k].receivedWeek >= requestWeeks {
            list[k].status = .lapsed
            send(&s, list[k], .decline)
        }
        saveRequests(&s, companyID, list.filter { $0.status == .open || ($0.status == .accepted && $0.endWeek == nil) || s.week - $0.receivedWeek <= 8 })
    }

    public static func products(_ s: GameState, companyID: Int, data: GameData) -> [DeskProduct] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], eligible(co, bd) else { return [] }
        let w = World(state: s, data: data)
        let ref = referencePrice(co, w)
        let output = weeklyOutput(co, bd, w)
        let made = madeLastWeek(co, bd, w)
        return lines(bd).map { l in
            let sold = soldLastWeek(s, companyID: companyID, product: l.id)
            return DeskProduct(id: l.id, name: l.name, listPrice: listPrice(s, companyID: companyID, product: l.id), referencePrice: ref, weeklyOutput: output,
                               madeLastWeek: made, committed: committed(s, companyID: companyID, product: l.id), soldLastWeek: sold.units, soldUnitPrice: sold.unitPrice)
        }
    }
}
