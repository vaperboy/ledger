import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct StaffPerksPreview: Equatable, Sendable {
    public var monthly = 0.0
    public var quitChange = 0.0
    public var askChange = 0.0

    public init(monthly: Double = 0, quitChange: Double = 0, askChange: Double = 0) {
        self.monthly = monthly
        self.quitChange = quitChange
        self.askChange = askChange
    }
}

public extension GameEngine {
    var staffPerkOptions: [StaffPerks.Perk] { StaffPerks.all }
    func staffPerkIsOn(companyID: Int, perk: String) -> Bool { state.company(companyID).map { StaffPerks.isOn($0, perk) } ?? false }
    func staffPerkMonthlyCost(companyID: Int, perk: String) -> Double {
        guard let co = state.company(companyID), let p = StaffPerks.perk(perk) else { return 0 }
        if p.id == "car" { return CompanyCarPerk.monthlyCost(state, co, data: data) }
        return StaffPerks.monthlyCost(co, p, currency: World(state: state, data: data).currency(co), state: state)
    }
    func staffPerksMonthlyTotal(companyID: Int) -> Double {
        guard let co = state.company(companyID) else { return 0 }
        return StaffPerks.onPerks(co).reduce(0) { $0 + staffPerkMonthlyCost(companyID: companyID, perk: $1.id) }
    }
    func staffPerksPreview(companyID: Int, on: Set<String>) -> StaffPerksPreview {
        guard let co = state.company(companyID) else { return StaffPerksPreview() }
        var probe = state
        for p in StaffPerks.all where StaffPerks.isOn(co, p.id) != on.contains(p.id) {
            StaffPerks.set(&probe, companyID: companyID, perk: p.id, on: on.contains(p.id))
        }
        guard let after = probe.company(companyID) else { return StaffPerksPreview() }
        let currency = World(state: probe, data: data).currency(after)
        let monthly = StaffPerks.onPerks(after).reduce(0.0) { sum, p in
            sum + (p.id == "car" ? CompanyCarPerk.monthlyCost(probe, after, data: data) : StaffPerks.monthlyCost(after, p, currency: currency, state: probe))
        }
        let staff = probe.staff(of: after)
        let count = Double(max(1, staff.count))
        let stay = staff.isEmpty ? 1 : staff.reduce(0.0) { $0 + StaffPerks.quitFactor(after, $1) } / count
        let pull = staff.isEmpty ? StaffPerks.pull(after) : staff.reduce(0.0) { $0 + StaffPerks.pull(after, role: $1.role) } / count
        return StaffPerksPreview(monthly: monthly, quitChange: stay - 1, askChange: -Hiring.askCutPerPull * pull)
    }
    func companyCarRecipients(companyID: Int) -> [CompanyCarPerk.Recipient] { CompanyCarPerk.recipients(state, companyID: companyID) }
    @discardableResult mutating func toggleStaffPerk(companyID: Int, perk: String) -> Bool? {
        var r: Bool?
        update { s, d, _ in r = StaffPerks.toggle(&s, companyID: companyID, perk: perk, data: d) }
        return r
    }

    func staffPerkMonthlyCost(companyID: Int, perk: String, group: String) -> Double {
        guard let co = state.company(companyID), let p = StaffPerks.perk(perk) else { return 0 }
        var only = p
        only.groups = [group]
        var probe = co
        var f = probe.value("perks58"); if f.isNull { f = .object([:]) }
        f[perk] = .number(1); probe.set("perks58", f)
        return StaffPerks.monthlyCost(probe, only, currency: World(state: state, data: data).currency(co), state: state)
    }
    @discardableResult mutating func toggleStaffPerk(companyID: Int, perk: String, group: String) -> Bool? {
        var r: Bool?
        update { s, d, _ in
            r = StaffPerks.toggle(&s, companyID: companyID, perk: perk, group: group)
            if perk == "car", r == true, let i = s.companyIndex(companyID) { CompanyCarPerk.sync(&s, companyIndex: i, data: d) }
        }
        return r
    }

    var hostingVenues: [Luxury.Piece] { StaffPerks.venues(state, data: data) }
    func hostingCost(pieceID: Int) -> Double? { StaffPerks.hostingCost(state, data: data, pieceID: pieceID) }
    var hostingGuests: [StaffPerks.GuestOption] { StaffPerks.guests(state) }
    @discardableResult mutating func hostDeal(pieceID: Int, guest: StaffPerks.HostGuest) -> StaffPerks.HostResult {
        var r = StaffPerks.HostResult.none
        update { s, d, _ in
            r = StaffPerks.host(&s, data: d, pieceID: pieceID, guest: guest)
            if case .ok(let title, let body) = r { s.addMessage(kind: "info", from: "Your evening", title: title, body: body, tone: "good") }
        }
        return r
    }

    var lendablePieces: [Luxury.Piece] { StaffPerks.lendable(state) }
    var rewardCandidates: [StaffPerks.Reward] { StaffPerks.rewards(state) }
    func lentTo(pieceID: Int) -> (name: String, until: Int)? { StaffPerks.lentTo(state, pieceID: pieceID) }
    @discardableResult mutating func lendPiece(pieceID: Int, companyID: Int, staffID: Int?) -> StaffPerks.LendResult {
        var r = StaffPerks.LendResult.none
        update { s, _, _ in r = StaffPerks.lend(&s, pieceID: pieceID, companyID: companyID, staffID: staffID) }
        return r
    }

    var retirementHall: [(name: String, text: String, week: Int)] { Stories.hall(state) }
}

public struct StaffPerkStart: Equatable, Sendable {
    public var coveredPeople: Int
    public var monthlyPerPerson: Double
    public var onlyManagersAndLeads: Bool
}

public extension GameEngine {
    func staffPerkStart(companyID: Int, perk: String) -> StaffPerkStart? {
        guard let co = state.company(companyID), let p = StaffPerks.perk(perk) else { return nil }
        let world = World(state: state, data: data)
        let each: Double = p.costBasis == .person ? world.currency(co).scaledPrice(p.monthlyCost) : p.monthlyCost * world.country(co).medianMonthlyWage * world.currency(co).rate
        return StaffPerkStart(coveredPeople: StaffPerks.eligibleCount(state, co, p), monthlyPerPerson: each, onlyManagersAndLeads: p.keysOnly)
    }
}
