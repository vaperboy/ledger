import Foundation
import GameCore

public enum SupplyOffers {
    public enum Status: String, Equatable, Sendable { case sent, accepted, declined, expired }

    public struct Offer: Identifiable, Equatable, Sendable {
        public var id: String
        public var buyerID: Int
        public var lineID: String
        public var listingID: String
        public var supplierOwnerID: String
        public var supplierName: String
        public var generosity: SupplyGenerosity
        public var units: Int
        public var status: Status = .sent
        public var sentWeek: Int = 0
        public var answeredWeek: Int? = nil
        public var isOpen: Bool { status == .sent }

        public init(id: String, buyerID: Int, lineID: String, listingID: String, supplierOwnerID: String, supplierName: String, generosity: SupplyGenerosity, units: Int,
                    status: Status = .sent, sentWeek: Int = 0, answeredWeek: Int? = nil) {
            self.id = id; self.buyerID = buyerID; self.lineID = lineID; self.listingID = listingID; self.supplierOwnerID = supplierOwnerID; self.supplierName = supplierName
            self.generosity = generosity; self.units = units; self.status = status; self.sentWeek = sentWeek; self.answeredWeek = answeredWeek
        }
    }

    public static let offerWeeks = SalesDesk.requestWeeks
    public static let keepWeeks = 8
    public static let keptLimit = 60

    static func record(_ s: GameState) -> JSONValue { s.rest["sofr"] ?? .object([:]) }

    static func save(_ s: inout GameState, offers: [Offer]) {
        if offers.isEmpty { s.rest.removeValue(forKey: "sofr"); return }
        s.rest["sofr"] = .object(["o": .array(offers.map(json))])
    }

    static func json(_ o: Offer) -> JSONValue {
        var j: [String: JSONValue] = ["id": .string(o.id), "b": .number(Double(o.buyerID)), "ln": .string(o.lineID), "li": .string(o.listingID), "ow": .string(o.supplierOwnerID),
                                      "nm": .string(o.supplierName), "gn": .string(o.generosity.rawValue), "u": .number(Double(o.units)),
                                      "st": .string(o.status.rawValue), "w0": .number(Double(o.sentWeek))]
        if let w = o.answeredWeek { j["w1"] = .number(Double(w)) }
        return .object(j)
    }

    static func offer(_ j: JSONValue) -> Offer {
        Offer(id: j["id"].string, buyerID: j["b"].int, lineID: j["ln"].string, listingID: j["li"].string, supplierOwnerID: j["ow"].string, supplierName: j["nm"].string,
              generosity: SupplyGenerosity.of(j["gn"].string), units: j["u"].int, status: Status(rawValue: j["st"].string) ?? .expired, sentWeek: j["w0"].int,
              answeredWeek: j["w1"].isNull ? nil : j["w1"].int)
    }

    public static func offers(_ s: GameState, buyer: Int? = nil) -> [Offer] {
        record(s)["o"].array.map { offer($0) }.filter { buyer == nil || $0.buyerID == buyer }
    }

    public static func send(_ s: inout GameState, offer o: Offer) -> String? {
        guard s.company(o.buyerID)?.status.isLive == true else { return "That company is not trading." }
        guard !o.id.isEmpty, !offers(s).contains(where: { $0.id == o.id }) else { return "That offer was already sent." }
        guard o.units >= 1, o.units <= SalesDesk.maxWeeklyUnits else { return "Ask for between 1 and \(SalesDesk.maxWeeklyUnits) units a week." }
        if offers(s, buyer: o.buyerID).contains(where: { $0.isOpen && $0.lineID == o.lineID && $0.listingID == o.listingID }) {
            return "This supplier already has an open offer for that line."
        }
        var sent = o
        sent.status = .sent
        sent.sentWeek = s.week
        sent.answeredWeek = nil
        save(&s, offers: offers(s) + [sent])
        return nil
    }

    @discardableResult
    public static func answer(_ s: inout GameState, id: String, status: Status) -> Bool {
        var list = offers(s)
        guard let k = list.firstIndex(where: { $0.id == id }), list[k].isOpen, status != .sent else { return false }
        list[k].status = status
        list[k].answeredWeek = s.week
        save(&s, offers: list)
        return true
    }

    public static func weekly(_ s: inout GameState) {
        var os = offers(s)
        for k in os.indices where os[k].isOpen && s.week - os[k].sentWeek >= offerWeeks {
            os[k].status = .expired
            os[k].answeredWeek = s.week
        }
        os = os.filter { s.company($0.buyerID)?.status.isLive == true && ($0.isOpen || s.week - ($0.answeredWeek ?? $0.sentWeek) <= keepWeeks) }
        if os.count > keptLimit { os = Array(os.suffix(keptLimit)) }
        save(&s, offers: os)
    }
}
