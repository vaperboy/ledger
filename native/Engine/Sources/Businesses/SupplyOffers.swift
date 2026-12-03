import Foundation
import GameCore

public enum SupplyOffers {
    public enum Status: String, Equatable, Sendable { case sent, countered, accepted, declined, expired }
    public enum WantStatus: String, Equatable, Sendable { case open, filled, withdrawn, expired }

    public struct Counter: Equatable, Sendable {
        public var unitFactor: Double
        public var units: Int
        public var weeks: Int
        public init(unitFactor: Double, units: Int, weeks: Int) { self.unitFactor = unitFactor; self.units = units; self.weeks = weeks }
    }

    public struct Offer: Identifiable, Equatable, Sendable {
        public var id: String
        public var buyerID: Int
        public var lineID: String
        public var listingID: String
        public var supplierOwnerID: String
        public var supplierName: String
        public var unitFactor: Double
        public var units: Int
        public var weeks: Int
        public var status: Status = .sent
        public var sentWeek: Int = 0
        public var answeredWeek: Int? = nil
        public var counter: Counter? = nil
        public var isOpen: Bool { status == .sent || status == .countered }

        public init(id: String, buyerID: Int, lineID: String, listingID: String, supplierOwnerID: String, supplierName: String, unitFactor: Double, units: Int, weeks: Int,
                    status: Status = .sent, sentWeek: Int = 0, answeredWeek: Int? = nil, counter: Counter? = nil) {
            self.id = id; self.buyerID = buyerID; self.lineID = lineID; self.listingID = listingID; self.supplierOwnerID = supplierOwnerID; self.supplierName = supplierName
            self.unitFactor = unitFactor; self.units = units; self.weeks = weeks; self.status = status; self.sentWeek = sentWeek; self.answeredWeek = answeredWeek; self.counter = counter
        }
    }

    public struct Want: Identifiable, Equatable, Sendable {
        public var id: String
        public var buyerID: Int
        public var lineID: String
        public var units: Int
        public var weeks: Int
        public var status: WantStatus = .open
        public var postedWeek: Int = 0
        public var closedWeek: Int? = nil
        public var isOpen: Bool { status == .open }

        public init(id: String, buyerID: Int, lineID: String, units: Int, weeks: Int, status: WantStatus = .open, postedWeek: Int = 0, closedWeek: Int? = nil) {
            self.id = id; self.buyerID = buyerID; self.lineID = lineID; self.units = units; self.weeks = weeks; self.status = status; self.postedWeek = postedWeek; self.closedWeek = closedWeek
        }
    }

    public static let priceBand: ClosedRange<Double> = 0.5...2
    public static let weeksRange: ClosedRange<Int> = 1...52
    public static let offerWeeks = SalesDesk.requestWeeks
    public static let wantWeeks = 4
    public static let keepWeeks = 8
    public static let keptLimit = 60

    static func record(_ s: GameState) -> JSONValue { s.rest["sofr"] ?? .object([:]) }

    static func save(_ s: inout GameState, offers: [Offer], wants: [Want]) {
        if offers.isEmpty && wants.isEmpty { s.rest.removeValue(forKey: "sofr"); return }
        s.rest["sofr"] = .object(["o": .array(offers.map(json)), "w": .array(wants.map(json))])
    }

    static func json(_ o: Offer) -> JSONValue {
        var j: [String: JSONValue] = ["id": .string(o.id), "b": .number(Double(o.buyerID)), "ln": .string(o.lineID), "li": .string(o.listingID), "ow": .string(o.supplierOwnerID),
                                      "nm": .string(o.supplierName), "uf": .number(o.unitFactor), "u": .number(Double(o.units)), "wk": .number(Double(o.weeks)),
                                      "st": .string(o.status.rawValue), "w0": .number(Double(o.sentWeek))]
        if let w = o.answeredWeek { j["w1"] = .number(Double(w)) }
        if let c = o.counter { j["c"] = .object(["uf": .number(c.unitFactor), "u": .number(Double(c.units)), "wk": .number(Double(c.weeks))]) }
        return .object(j)
    }

    static func offer(_ j: JSONValue) -> Offer {
        Offer(id: j["id"].string, buyerID: j["b"].int, lineID: j["ln"].string, listingID: j["li"].string, supplierOwnerID: j["ow"].string, supplierName: j["nm"].string,
              unitFactor: j["uf"].double, units: j["u"].int, weeks: j["wk"].int, status: Status(rawValue: j["st"].string) ?? .expired, sentWeek: j["w0"].int,
              answeredWeek: j["w1"].isNull ? nil : j["w1"].int,
              counter: j["c"].isNull ? nil : Counter(unitFactor: j["c"]["uf"].double, units: j["c"]["u"].int, weeks: j["c"]["wk"].int))
    }

    static func json(_ w: Want) -> JSONValue {
        var j: [String: JSONValue] = ["id": .string(w.id), "b": .number(Double(w.buyerID)), "ln": .string(w.lineID), "u": .number(Double(w.units)), "wk": .number(Double(w.weeks)),
                                      "st": .string(w.status.rawValue), "w0": .number(Double(w.postedWeek))]
        if let c = w.closedWeek { j["w1"] = .number(Double(c)) }
        return .object(j)
    }

    static func want(_ j: JSONValue) -> Want {
        Want(id: j["id"].string, buyerID: j["b"].int, lineID: j["ln"].string, units: j["u"].int, weeks: j["wk"].int, status: WantStatus(rawValue: j["st"].string) ?? .expired,
             postedWeek: j["w0"].int, closedWeek: j["w1"].isNull ? nil : j["w1"].int)
    }

    public static func offers(_ s: GameState, buyer: Int? = nil) -> [Offer] {
        record(s)["o"].array.map { offer($0) }.filter { buyer == nil || $0.buyerID == buyer }
    }

    public static func wants(_ s: GameState, buyer: Int? = nil) -> [Want] {
        record(s)["w"].array.map { want($0) }.filter { buyer == nil || $0.buyerID == buyer }
    }

    public static func send(_ s: inout GameState, offer o: Offer) -> String? {
        guard s.company(o.buyerID)?.status.isLive == true else { return "That company is not trading." }
        guard !o.id.isEmpty, !offers(s).contains(where: { $0.id == o.id }) else { return "That offer was already sent." }
        guard o.units >= 1, o.units <= SalesDesk.maxWeeklyUnits else { return "Ask for between 1 and \(SalesDesk.maxWeeklyUnits) units a week." }
        guard weeksRange.contains(o.weeks) else { return "The contract can run from \(weeksRange.lowerBound) to \(weeksRange.upperBound) weeks." }
        guard o.unitFactor.isFinite, priceBand.contains(o.unitFactor) else { return "The price must stay within half to double the market price." }
        if offers(s, buyer: o.buyerID).contains(where: { $0.isOpen && $0.lineID == o.lineID && $0.listingID == o.listingID }) {
            return "This supplier already has an open offer for that line."
        }
        var sent = o
        sent.status = .sent
        sent.sentWeek = s.week
        sent.answeredWeek = nil
        sent.counter = nil
        save(&s, offers: offers(s) + [sent], wants: wants(s))
        return nil
    }

    @discardableResult
    public static func answer(_ s: inout GameState, id: String, status: Status, counter: Counter? = nil) -> Bool {
        var list = offers(s)
        guard let k = list.firstIndex(where: { $0.id == id }), list[k].isOpen, status != .sent else { return false }
        if status == .countered {
            guard let c = counter, priceBand.contains(c.unitFactor), c.units >= 1, weeksRange.contains(c.weeks) else { return false }
            list[k].counter = c
            list[k].status = .countered
            save(&s, offers: list, wants: wants(s))
            return true
        }
        list[k].status = status
        list[k].answeredWeek = s.week
        save(&s, offers: list, wants: wants(s))
        return true
    }

    public static func acceptCounter(_ s: inout GameState, id: String) -> Offer? {
        var list = offers(s)
        guard let k = list.firstIndex(where: { $0.id == id }), list[k].status == .countered, let c = list[k].counter else { return nil }
        list[k].unitFactor = c.unitFactor
        list[k].units = c.units
        list[k].weeks = c.weeks
        list[k].counter = nil
        list[k].status = .accepted
        list[k].answeredWeek = s.week
        save(&s, offers: list, wants: wants(s))
        return list[k]
    }

    @discardableResult
    public static func declineCounter(_ s: inout GameState, id: String) -> Bool {
        var list = offers(s)
        guard let k = list.firstIndex(where: { $0.id == id }), list[k].status == .countered else { return false }
        list[k].status = .declined
        list[k].answeredWeek = s.week
        save(&s, offers: list, wants: wants(s))
        return true
    }

    public static func postWant(_ s: inout GameState, want w: Want) -> String? {
        guard s.company(w.buyerID)?.status.isLive == true else { return "That company is not trading." }
        guard !w.id.isEmpty, !wants(s).contains(where: { $0.id == w.id }) else { return "That request was already posted." }
        guard w.units >= 1, w.units <= SalesDesk.maxWeeklyUnits else { return "Ask for between 1 and \(SalesDesk.maxWeeklyUnits) units a week." }
        guard weeksRange.contains(w.weeks) else { return "The contract can run from \(weeksRange.lowerBound) to \(weeksRange.upperBound) weeks." }
        if wants(s, buyer: w.buyerID).contains(where: { $0.isOpen && $0.lineID == w.lineID }) { return "This line already has an open request." }
        var posted = w
        posted.status = .open
        posted.postedWeek = s.week
        posted.closedWeek = nil
        save(&s, offers: offers(s), wants: wants(s) + [posted])
        return nil
    }

    @discardableResult
    public static func withdrawWant(_ s: inout GameState, id: String) -> Bool {
        closeWant(&s, status: .withdrawn) { $0.id == id }
    }

    @discardableResult
    static func fillWants(_ s: inout GameState, buyer: Int, line: String) -> Bool {
        closeWant(&s, status: .filled) { $0.buyerID == buyer && $0.lineID == line }
    }

    private static func closeWant(_ s: inout GameState, status: WantStatus, where match: (Want) -> Bool) -> Bool {
        var list = wants(s)
        var changed = false
        for k in list.indices where list[k].isOpen && match(list[k]) {
            list[k].status = status
            list[k].closedWeek = s.week
            changed = true
        }
        if changed { save(&s, offers: offers(s), wants: list) }
        return changed
    }

    public static func weekly(_ s: inout GameState) {
        var os = offers(s)
        var ws = wants(s)
        for k in os.indices where os[k].isOpen && s.week - os[k].sentWeek >= offerWeeks {
            os[k].status = .expired
            os[k].answeredWeek = s.week
        }
        for k in ws.indices where ws[k].isOpen && s.week - ws[k].postedWeek >= wantWeeks {
            ws[k].status = .expired
            ws[k].closedWeek = s.week
        }
        os = os.filter { s.company($0.buyerID)?.status.isLive == true && ($0.isOpen || s.week - ($0.answeredWeek ?? $0.sentWeek) <= keepWeeks) }
        ws = ws.filter { s.company($0.buyerID)?.status.isLive == true && ($0.isOpen || s.week - ($0.closedWeek ?? $0.postedWeek) <= keepWeeks) }
        if os.count > keptLimit { os = Array(os.suffix(keptLimit)) }
        if ws.count > keptLimit { ws = Array(ws.suffix(keptLimit)) }
        save(&s, offers: os, wants: ws)
    }
}
