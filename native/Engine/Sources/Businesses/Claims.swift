import Foundation
import GameCore
import Countries
import Finance

public struct ClaimDraft: Equatable, Sendable {
    public var companyID: Int
    public var product: String
    public var title: String
    public var place: String
    public var damage: Double
    public var approved: Double
    public var insured: Double
    public var reliability: Double
    public var book: String?
    public var ownFirm: Int
    public var reducedByInsurer: Bool

    public init(companyID: Int, product: String, title: String, place: String, damage: Double, approved: Double, insured: Double,
                reliability: Double, book: String? = nil, ownFirm: Int = 0, reducedByInsurer: Bool = false) {
        self.companyID = companyID
        self.product = product
        self.title = title
        self.place = place
        self.damage = damage
        self.approved = approved
        self.insured = insured
        self.reliability = reliability
        self.book = book
        self.ownFirm = ownFirm
        self.reducedByInsurer = reducedByInsurer
    }
}

public enum ClaimStage: Int, Sendable, CaseIterable { case reported, checked, approved, paid }

public struct InsuranceClaim: Equatable, Sendable, Identifiable {
    public var id: Int
    public var companyID: Int
    public var product: String
    public var title: String
    public var place: String
    public var damage: Double
    public var approved: Double
    public var advanced: Double
    public var insured: Double
    public var filed: Int
    public var checkedDay: Int
    public var approvedDay: Int
    public var due: Int
    public var paidDay: Int?
    public var reducedByInsurer: Bool
    public var book: String?
    public var ownFirm: Int

    public var yourPart: Double { max(0, damage - approved) }
    public var received: Double { paidDay == nil ? advanced : approved }
    public var isOpen: Bool { paidDay == nil }

    public func stage(on day: Int) -> ClaimStage {
        if paidDay != nil { return .paid }
        if day >= approvedDay { return .approved }
        return day >= checkedDay ? .checked : .reported
    }

    var json: JSONValue {
        var o: [String: JSONValue] = [
            "id": .number(Double(id)), "co": .number(Double(companyID)), "p": .string(product), "t": .string(title), "at": .string(place),
            "dmg": .number(damage), "ok": .number(approved), "adv": .number(advanced), "max": .number(insured),
            "d0": .number(Double(filed)), "d1": .number(Double(checkedDay)), "d2": .number(Double(approvedDay)), "d3": .number(Double(due)),
            "own": .number(Double(ownFirm)), "cut": .bool(reducedByInsurer),
        ]
        if let paidDay { o["paid"] = .number(Double(paidDay)) }
        if let book { o["bk"] = .string(book) }
        return .object(o)
    }

    init(_ j: JSONValue) {
        id = j["id"].int; companyID = j["co"].int; product = j["p"].string; title = j["t"].string; place = j["at"].string
        damage = j["dmg"].double; approved = j["ok"].double; advanced = j["adv"].double; insured = j["max"].double
        filed = j["d0"].int; checkedDay = j["d1"].int; approvedDay = j["d2"].int; due = j["d3"].int
        paidDay = j["paid"].isNull ? nil : j["paid"].int
        reducedByInsurer = j["cut"].bool
        book = j["bk"].isNull ? nil : j["bk"].string
        ownFirm = j["own"].int
    }
}

public enum Claims {
    public static let shortestWait = 7
    public static let longestWait = 14
    public static let buildingReliability = 0.93
    static let slowestReliability = 0.7
    static let fastestReliability = 0.99
    static let keptPaid = 20
    static let paidLabel = "Insurance payout"

    public static func today(_ s: GameState) -> Int { s.week * 7 + s.day }

    public static func waitDays(reliability: Double) -> Int {
        let share = clamp((reliability - slowestReliability) / (fastestReliability - slowestReliability), 0, 1)
        return longestWait - Int((share * Double(longestWait - shortestWait)).rounded())
    }

    public static func all(_ s: GameState) -> [InsuranceClaim] { (s.rest[StateKey.claims]?.array ?? []).map(InsuranceClaim.init) }

    public static func paidInYear(_ s: GameState) -> Double {
        let year = GameCalendar.year(week: s.week)
        return all(s).reduce(0) { sum, claim in
            var total = 0.0
            if claim.advanced > 0, GameCalendar.year(week: claim.filed / 7) == year { total += claim.advanced }
            if let day = claim.paidDay, GameCalendar.year(week: day / 7) == year { total += claim.approved - claim.advanced }
            return sum + total
        }
    }

    @discardableResult
    public static func file(_ s: inout GameState, _ draft: ClaimDraft) -> Double {
        let approved = jsRound(min(max(0, draft.approved), max(0, draft.insured)))
        guard approved > 0 else { return 0 }
        let day = today(s)
        let wait = waitDays(reliability: draft.reliability)
        let claim = InsuranceClaim(.object([:])).filled(draft, id: (all(s).map(\.id).max() ?? 0) + 1, approved: approved, day: day, wait: wait)
        save(&s, all(s) + [claim])
        return approved
    }

    public static func runDay(_ s: inout GameState) {
        advanceShortfall(&s)
        var list = all(s)
        let day = today(s)
        var changed = false
        for i in list.indices where list[i].isOpen && day >= list[i].due {
            let rest = list[i].approved - list[i].advanced
            pay(&s, list[i], rest)
            list[i].paidDay = day
            changed = true
            s.note("Your insurer paid the claim: \(list[i].title), \(list[i].place), {m:\(Int(list[i].approved))}.", tone: "good", companyID: list[i].companyID)
        }
        if changed { save(&s, list) }
    }

    public static func advanceShortfall(_ s: inout GameState) {
        guard s.cash < 0, s.rest[StateKey.claims] != nil else { return }
        var list = all(s)
        var changed = false
        for i in list.indices where list[i].isOpen && s.cash < 0 {
            let amount = min(list[i].approved - list[i].advanced, (-s.cash).rounded(.up))
            guard amount > 0 else { continue }
            pay(&s, list[i], amount)
            list[i].advanced += amount
            changed = true
            s.note("Your insurer paid {m:\(Int(amount))} early on the claim for \(list[i].place), so the account does not go below zero.", tone: "n", companyID: list[i].companyID)
        }
        if changed { save(&s, list) }
    }

    private static func pay(_ s: inout GameState, _ claim: InsuranceClaim, _ amount: Double) {
        guard amount > 0 else { return }
        if claim.companyID != 0, s.companyIndex(claim.companyID) != nil {
            Payments.companyReceives(&s, companyID: claim.companyID, amount: amount, category: nil, label: paidLabel)
            if let book = claim.book { Payments.book(&s, companyID: claim.companyID, category: book, amount: book == "loss" ? -amount : amount) }
        } else {
            Payments.playerReceives(&s, amount, label: paidLabel, companyID: claim.companyID)
            if claim.book == "oth" { s.books.add("oth", -jsRound(amount)) }
        }
        if claim.ownFirm != 0, let i = s.companyIndex(claim.ownFirm), s.companies[i].status == .open {
            Payments.companyPays(&s, companyID: claim.ownFirm, amount: amount, category: "oth", label: "Claim paid for \(claim.place)")
            var model = s.companies[i].value(CompanyKey.tradeModel)
            model["claims"] = .number(model["claims"].double + amount)
            s.companies[i].set(CompanyKey.tradeModel, model)
        }
    }

    private static func save(_ s: inout GameState, _ list: [InsuranceClaim]) {
        let year = GameCalendar.year(week: s.week)
        let old = list.filter { c in c.paidDay.map { GameCalendar.year(week: $0 / 7) < year } ?? false }.map(\.id)
        let dropped = Set(old.dropLast(keptPaid))
        s.rest[StateKey.claims] = .array(list.filter { !dropped.contains($0.id) }.map(\.json))
    }
}

extension InsuranceClaim {
    func filled(_ draft: ClaimDraft, id number: Int, approved amount: Double, day: Int, wait: Int) -> InsuranceClaim {
        var claim = self
        claim.id = number
        claim.companyID = draft.companyID
        claim.product = draft.product
        claim.title = draft.title
        claim.place = draft.place
        claim.damage = max(jsRound(draft.damage), amount)
        claim.approved = amount
        claim.insured = draft.insured
        claim.filed = day
        claim.checkedDay = day + max(1, wait * 3 / 10)
        claim.approvedDay = day + wait * 2 / 3
        claim.due = day + wait
        claim.reducedByInsurer = draft.reducedByInsurer
        claim.book = draft.book
        claim.ownFirm = draft.ownFirm
        return claim
    }
}

public enum CoverLimits {
    static let propertyFloor = 100_000.0
    static let activityFloor = 250_000.0

    public static func insuredAmount(_ co: Company, product: String, _ w: World) -> Double {
        let size = max(1, co.size)
        let currency = w.currency(co)
        if product == "stock" { return jsRound(max(0, co.inventory)) }
        if product == "prop" {
            let owned = w.state.locations(ofBusiness: co.id).filter { $0.owned }.reduce(0) { $0 + $1.value }
            return jsRound(max(currency.scaledPrice(propertyFloor) * size, CompanyFigures.equipmentBookValue(co, in: w.state) + co.inventory + owned))
        }
        let yearRevenue = co.activity.year["rev"] ?? 0
        return jsRound(max(currency.scaledPrice(activityFloor) * size, max(yearRevenue, co.lastWeek.revenue * 52)))
    }

    @discardableResult
    public static func claim(_ s: inout GameState, companyID: Int, product: String, title: String, damage: Double, approved: Double, book: String?, data: GameData, insurerMayReduce: Bool = true) -> Double {
        guard let i = s.companyIndex(companyID) else { return 0 }
        let co = s.companies[i]
        let afterInsurer = insurerMayReduce ? Advisers.claimApproved(&s, i, amount: approved) : approved
        return Claims.file(&s, ClaimDraft(companyID: companyID, product: product, title: title, place: co.name, damage: damage, approved: afterInsurer,
                                          insured: insuredAmount(co, product: product, World(state: s, data: data)),
                                          reliability: Advisers.payoutReliability(co), book: book,
                                          ownFirm: Advisers.ownInsurerFirm(s, co), reducedByInsurer: afterInsurer < approved))
    }
}
