import Foundation
import GameCore
import Finance
import LateGame
import PlayerMarket

public enum PremisesLease {
    public static func today(_ s: GameState) -> Int { s.week * 7 + s.day }

    public static func lease(_ s: GameState, businessID: Int) -> Lease? {
        guard let building = s.premisesRecord(ofBusiness: businessID)?.ref else { return nil }
        return lease(s, building: building)
    }

    public static func lease(_ s: GameState, building: AssetRef) -> Lease? {
        s.lease(on: building).flatMap { $0.tenant == s.playerOwner ? $0 : nil }
    }

    public static func leases(_ s: GameState, businessID: Int) -> [Lease] {
        s.locationRecords(ofBusiness: businessID).compactMap { lease(s, building: $0.ref) }
    }

    public static func accrue(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        let id = s.companies[i].id
        let held = leases(s, businessID: id)
        guard !held.isEmpty else { return }
        let w = World(state: s, data: data)
        var total = 0.0
        for var lease in held {
            if today(s) >= lease.termEndDay && lease.noticeGivenBy == nil {
                lease.monthlyRent = w.currency(s.companies[i]).tidy(lease.monthlyRent * (1 + max(0, s.economy.inflation)))
                lease.startDay = lease.termEndDay
                s.replaceLease(lease)
            }
            total += LeaseTerms.weekly(monthly: lease.monthlyRent)
        }
        guard total > 0 else { return }
        var co = s.companies[i]
        var r = total
        let r27 = co.value(CompanyKey.flags)["rent27"]
        if !r27.isNull, s.week < r27["until"].int, r27["m"].double > 0 { r *= r27["m"].double }
        r *= 1 - s.directorRentCut
        s.bills.add("rent", by: id, r)
        var b = co.activity; b.add("rent", r); co.activity = b
        s.books.add("rent", r)
        s.companies[i] = co
    }

    public static func settled(_ s: inout GameState, businessID: Int, due: Double, paid: Double) {
        let all = leases(s, businessID: businessID)
        let rentTotal = all.reduce(0) { $0 + $1.monthlyRent }
        guard rentTotal > 0 else { return }
        for var lease in all {
            let share = lease.monthlyRent / rentTotal
            var market = MarketState()
            var charged = lease
            charged.arrears = 0
            charged.monthlyRent = due * share
            charged.nextRentDueDay = today(s)
            market.leases = [charged]
            guard case .success(let outcome) = LeaseActions.collectRent(state: market, leaseID: charged.id, today: today(s), tenantFunds: paid * share), let after = outcome.state.lease(charged.id) else { continue }
            lease.arrears = after.arrears
            lease.missedPayments = after.missedPayments
            lease.nextRentDueDay = today(s) + MarketCalendar.monthDays
            s.replaceLease(lease)
        }
    }

    public static func giveNotice(_ s: inout GameState, businessID: Int, building: AssetRef? = nil) -> Bool {
        guard let lease = building.flatMap({ lease(s, building: $0) }) ?? lease(s, businessID: businessID) else { return false }
        var market = MarketState()
        market.leases = [lease]
        guard case .success(let outcome) = LeaseActions.giveNotice(state: market, leaseID: lease.id, by: s.playerOwner, today: today(s)), let after = outcome.state.lease(lease.id) else { return false }
        s.replaceLease(after)
        return true
    }

    public static func exitCost(_ s: GameState, businessID: Int, building: AssetRef? = nil) -> Double {
        guard let lease = building.flatMap({ lease(s, building: $0) }) ?? lease(s, businessID: businessID) else { return 0 }
        let end = max(today(s) + MarketCalendar.noticeDays, lease.endsOnDay ?? lease.termEndDay)
        return jsRound(lease.monthlyRent * Double(end - today(s)) / Double(MarketCalendar.monthDays))
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        var market = MarketState()
        market.leases = s.leases.filter { $0.tenant == s.playerOwner }
        for lease in market.leases.sorted(by: { $0.id < $1.id }) where lease.canBeEvicted && ComputerLandlords.isComputerPlayer(lease.landlord) {
            if case .success(let outcome) = LeaseActions.evict(state: market, leaseID: lease.id, by: lease.landlord) {
                market = outcome.state
                end(&s, lease: lease, evicted: true)
            }
        }
        let outcome = LeaseActions.settleEnded(state: market, today: today(s))
        for case .leaseEnded(let lease, _) in outcome.effects { end(&s, lease: lease, evicted: false) }
    }

    static func end(_ s: inout GameState, lease: Lease, evicted: Bool) {
        guard let record = s.holdings.record(lease.building) else { s.endLease(on: lease.building); return }
        let businessID = record.usedBy
        let deposit = record.detail[BuildingDetail.deposit]?.double ?? 0
        let refund = max(0, deposit - (evicted ? lease.arrears : 0))
        if let businessID, refund > 0 { Payments.companyReceives(&s, companyID: businessID, amount: refund, category: nil, label: "Lease deposit returned") }
        s.endLease(on: lease.building)
        s.setBuildingDetail(lease.building, BuildingDetail.deposit, nil)
        guard let businessID, let name = s.company(businessID)?.name else { return }
        s.stopUsingBuilding(lease.building)
        s.refreshFlagship(ofBusiness: businessID)
        let place = record.detail[BuildingDetail.title]?.string ?? "the premises"
        s.addMessage(from: name, title: evicted ? "\(name) was evicted" : "The lease of \(name) has ended",
                     body: evicted ? "Two months of rent went unpaid, so the landlord ended the lease on \(place). The business has no premises." : "The lease on \(place) has run out. The business has no premises.",
                     companyID: businessID, tone: "bad", sev: 3)
    }
}
