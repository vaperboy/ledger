import Foundation
import GameCore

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

    public var isOwn: Bool { source == .ownProduction }
    public var key: String { sellerID ?? "own" }
    public var sellerID: String? { if case .seller(let id) = source { return id } else { return nil } }

    init(_ j: JSONValue) {
        id = j["id"].int; companyID = j["b"].int; good = GoodID(rawValue: j["g"].string)
        source = j["k"].string == "own" ? .ownProduction : .seller(j["o"].string)
        sellerName = j["o"].string.hasPrefix("cp-") && j["k"].string != "own" ? ComputerLandlords.governmentImportsName : j["nm"].string; unitPrice = j["p"].double; unitsPerWeek = j["u"].int
        startWeek = j["w0"].int; endWeek = j["w1"].int
        lastDeliveryWeek = j["lw"].int; delivered = j["dl"].int; spent = j["sp"].double; saved = j["sv"].double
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
                 "dl": .number(Double(delivered)), "sp": .number(spent), "sv": .number(saved)])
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
