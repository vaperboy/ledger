import Foundation
import GameCore
import Countries

public struct SupplierContract: Equatable, Identifiable, Sendable {
    public enum Source: Equatable, Sendable {
        case seller(String)
        case ownProduction
    }

    public var id: Int
    public var companyID: Int
    public var good: GoodID
    public var source: Source
    public var sellerName: String
    public var unitPrice: Double
    public var unitsPerWeek: Int
    public var startWeek: Int
    public var endWeek: Int
    public var lastDeliveryWeek: Int
    public var delivered: Int
    public var spent: Double
    public var saved: Double
    public var noticeEndWeek: Int = 0

    public var isOnNotice: Bool { noticeEndWeek > 0 }
    public var isOwn: Bool { source == .ownProduction }
    public var key: String { sellerID ?? "own" }
    public var sellerID: String? { if case .seller(let id) = source { return id } else { return nil } }

    init(_ j: JSONValue) {
        id = j["id"].int; companyID = j["b"].int; good = GoodID(rawValue: j["g"].string)
        source = j["k"].string == "own" ? .ownProduction : .seller(j["o"].string)
        let seller = j["o"].string
        sellerName = seller.hasPrefix("cp-") && j["k"].string != "own" ? SupplierContract.tradeName(seller, good: GoodID(rawValue: j["g"].string)) ?? j["nm"].string : j["nm"].string
        unitPrice = j["p"].double; unitsPerWeek = j["u"].int
        startWeek = j["w0"].int; endWeek = j["w1"].int
        lastDeliveryWeek = j["lw"].int; delivered = j["dl"].int; spent = j["sp"].double; saved = j["sv"].double
        noticeEndWeek = j["ne"].int
    }

    private static let countries = try? CountryBook.bundled()

    private static func tradeName(_ seller: String, good: GoodID) -> String? {
        countries.map { ComputerLandlords.supplierName(.player(seller), good: good, countries: $0) }
    }

    public init(id: Int, companyID: Int, good: GoodID, source: Source, sellerName: String, unitPrice: Double, unitsPerWeek: Int, startWeek: Int, endWeek: Int) {
        self.id = id; self.companyID = companyID; self.good = good; self.source = source; self.sellerName = sellerName; self.unitPrice = unitPrice
        self.unitsPerWeek = unitsPerWeek; self.startWeek = startWeek; self.endWeek = endWeek
        lastDeliveryWeek = startWeek; delivered = 0; spent = 0; saved = 0
    }

    var json: JSONValue {
        .object(["id": .number(Double(id)), "b": .number(Double(companyID)), "g": .string(good.rawValue), "k": .string(isOwn ? "own" : "mkt"),
                 "o": .string(sellerID ?? ""), "nm": .string(sellerName), "p": .number(unitPrice), "u": .number(Double(unitsPerWeek)),
                 "w0": .number(Double(startWeek)), "w1": .number(Double(endWeek)), "lw": .number(Double(lastDeliveryWeek)),
                 "dl": .number(Double(delivered)), "sp": .number(spent), "sv": .number(saved), "ne": .number(Double(noticeEndWeek))])
    }
}

public struct SupplierWeekRecord: Equatable, Sendable {
    public var week: Int
    public var onTime: Bool

    public init(week: Int, onTime: Bool) {
        self.week = week
        self.onTime = onTime
    }
}

public struct SupplierStanding: Equatable, Sendable {
    public var weeksDelivered = 0
    public var weeksMissed = 0
    public var lastMissWeek = 0
    public var unitsDelivered = 0
    public var firstClientWeek = 0
    public var biggestOrder = 0
    public var biggestOrderWeek = 0
    public var biggestOrderClientID = 0
    public var peakClients = 0
    public var peakClientsWeek = 0
    public var cheapestWeeks = 0
    public var history: [SupplierWeekRecord] = []

    public static let historyKept = 12

    public init() {}

    public mutating func record(week: Int, onTime: Bool) {
        if let k = history.indices.last, history[k].week == week {
            history[k].onTime = history[k].onTime && onTime
        } else {
            history.append(SupplierWeekRecord(week: week, onTime: onTime))
        }
        history = Array(history.suffix(Self.historyKept))
    }

    public var reliability: Double? {
        let served = weeksDelivered + weeksMissed
        return served > 0 ? Double(weeksDelivered) / Double(served) : nil
    }

    init(_ j: JSONValue) {
        weeksDelivered = j["wd"].int; weeksMissed = j["wm"].int; lastMissWeek = j["lm"].int; unitsDelivered = j["ud"].int
        firstClientWeek = j["fc"].int; biggestOrder = j["bo"].int; biggestOrderWeek = j["bw"].int; biggestOrderClientID = j["bi"].int
        peakClients = j["pk"].int; peakClientsWeek = j["pw"].int; cheapestWeeks = j["ch"].int
        history = j["hi"].array.map { SupplierWeekRecord(week: $0["w"].int, onTime: $0["ok"].bool) }
    }

    var json: JSONValue {
        .object(["wd": .number(Double(weeksDelivered)), "wm": .number(Double(weeksMissed)), "lm": .number(Double(lastMissWeek)), "ud": .number(Double(unitsDelivered)),
                 "fc": .number(Double(firstClientWeek)), "bo": .number(Double(biggestOrder)), "bw": .number(Double(biggestOrderWeek)),
                 "bi": .number(Double(biggestOrderClientID)), "pk": .number(Double(peakClients)), "pw": .number(Double(peakClientsWeek)),
                 "ch": .number(Double(cheapestWeeks)),
                 "hi": .array(history.map { .object(["w": .number(Double($0.week)), "ok": .bool($0.onTime)]) })])
    }
}

public enum SupplierBook {
    static func record(_ s: GameState) -> JSONValue { s.rest[StateKey.supplierBook] ?? .object([:]) }

    public static func contracts(_ s: GameState) -> [SupplierContract] { record(s)["c"].array.map { SupplierContract($0) } }

    public static func contracts(_ s: GameState, companyID: Int) -> [SupplierContract] { contracts(s).filter { $0.companyID == companyID } }

    public static let maxSuppliersPerGood = 1

    public static func contracts(_ s: GameState, companyID: Int, good: GoodID) -> [SupplierContract] {
        contracts(s).filter { $0.companyID == companyID && $0.good == good }.sorted { ($0.unitPrice, $0.id) < ($1.unitPrice, $1.id) }
    }

    public static func contract(_ s: GameState, companyID: Int, good: GoodID, key: String) -> SupplierContract? {
        contracts(s).first { $0.companyID == companyID && $0.good == good && $0.key == key }
    }

    public static func hasSupplier(_ s: GameState, companyID: Int, good: GoodID) -> Bool {
        contracts(s).contains { $0.companyID == companyID && $0.good == good }
    }

    public static func noteDelivery(_ s: inout GameState, _ c: SupplierContract, units: Int) {
        guard let id = c.sellerID else { return }
        let week = s.week
        let clients = clients(s, sellerID: id)
        updateStanding(&s, sellerID: id) {
            $0.weeksDelivered += 1
            $0.record(week: week, onTime: true)
            $0.unitsDelivered += units
            if $0.firstClientWeek == 0 { $0.firstClientWeek = week }
            if c.unitsPerWeek > $0.biggestOrder { $0.biggestOrder = c.unitsPerWeek; $0.biggestOrderWeek = week; $0.biggestOrderClientID = c.companyID }
            if clients > $0.peakClients { $0.peakClients = clients; $0.peakClientsWeek = week }
        }
    }

    public static func standing(_ s: GameState, sellerID: String) -> SupplierStanding {
        let j = record(s)["h"][sellerID]
        return j.isNull ? SupplierStanding() : SupplierStanding(j)
    }

    public static func updateStanding(_ s: inout GameState, sellerID: String, _ change: (inout SupplierStanding) -> Void) {
        var rec = record(s)
        var all = rec["h"].object
        var standing = all[sellerID].map { $0.isNull ? SupplierStanding() : SupplierStanding($0) } ?? SupplierStanding()
        change(&standing)
        all[sellerID] = standing.json
        rec["h"] = .object(all)
        s.rest[StateKey.supplierBook] = rec
    }

    public static func clients(_ s: GameState, sellerID: String) -> Int {
        Set(contracts(s).filter { $0.sellerID == sellerID }.map(\.companyID)).count
    }

    public static func packed(_ s: GameState, companyID: Int) -> [JSONValue] {
        contracts(s, companyID: companyID).filter { !$0.isOwn }.map(\.json)
    }

    public static func unpack(_ s: inout GameState, _ rows: [JSONValue], companyID: Int, weeksLater: Int) {
        for row in rows {
            var c = SupplierContract(row)
            guard !c.isOwn else { continue }
            c.id = s.makeID()
            c.companyID = companyID
            c.startWeek += weeksLater
            c.endWeek += weeksLater
            c.lastDeliveryWeek += weeksLater
            if c.noticeEndWeek > 0 { c.noticeEndWeek += weeksLater }
            put(&s, c)
        }
    }

    public static func removeAll(_ s: inout GameState, companyID: Int) {
        guard contracts(s).contains(where: { $0.companyID == companyID }) else { return }
        save(&s, contracts(s).filter { $0.companyID != companyID })
    }

    static func save(_ s: inout GameState, _ list: [SupplierContract]) {
        var rec = record(s)
        rec["c"] = .array(list.map(\.json))
        s.rest[StateKey.supplierBook] = rec
    }

    @discardableResult
    public static func put(_ s: inout GameState, _ c: SupplierContract) -> Bool {
        var list = contracts(s).filter { !($0.companyID == c.companyID && $0.good == c.good) }
        list.append(c)
        save(&s, list.sorted { $0.id < $1.id })
        return true
    }

    public static func remove(_ s: inout GameState, companyID: Int, good: GoodID, key: String) {
        save(&s, contracts(s).filter { !($0.companyID == companyID && $0.good == good && $0.key == key) })
    }

    public static func update(_ s: inout GameState, companyID: Int, good: GoodID, key: String, _ change: (inout SupplierContract) -> Void) {
        var list = contracts(s)
        guard let k = list.firstIndex(where: { $0.companyID == companyID && $0.good == good && $0.key == key }) else { return }
        change(&list[k])
        save(&s, list)
    }

    public static func promised(_ s: GameState, sellerID: String, good: GoodID, excluding companyID: Int? = nil) -> Int {
        contracts(s).filter { $0.sellerID == sellerID && $0.good == good && $0.companyID != companyID }.reduce(0) { $0 + $1.unitsPerWeek }
    }

    public static func promisedOwn(_ s: GameState, good: GoodID, excluding companyID: Int? = nil) -> Int {
        contracts(s).filter { $0.isOwn && $0.good == good && $0.companyID != companyID }.reduce(0) { $0 + $1.unitsPerWeek }
    }

    public static func customers(_ s: GameState, sellerID: String, good: GoodID) -> Int {
        contracts(s).filter { $0.sellerID == sellerID && $0.good == good }.count
    }

    public static func groupMembers(_ s: GameState, good: GoodID, countryCode: String, excluding companyID: Int? = nil) -> Int {
        let buyers = Set(contracts(s).filter { !$0.isOwn && $0.good == good && $0.companyID != companyID }.map(\.companyID))
        return buyers.reduce(0) { total, id in
            guard let co = s.company(id), co.status == .open, co.countryCode == countryCode else { return total }
            return total + max(1, s.locationCount(ofBusiness: co.id))
        }
    }

    public static func groupRate(_ s: GameState, companyID: Int, good: GoodID) -> Double {
        guard let co = s.company(companyID) else { return 0 }
        let members = groupMembers(s, good: good, countryCode: co.countryCode, excluding: companyID) + max(1, s.locationCount(ofBusiness: co.id))
        return SupplierRules.groupRate(members: members)
    }
}
