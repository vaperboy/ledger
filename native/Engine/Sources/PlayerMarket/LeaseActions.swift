import GameCore

public enum LeaseActions {
    public static func giveNotice(state: MarketState, leaseID: Int, by party: OwnerRef, today: Int) -> Result<MarketOutcome, MarketError> {
        guard var lease = state.lease(leaseID) else { return .failure(.leaseNotFound) }
        guard let side = lease.side(of: party) else { return .failure(.notALeaseParty) }
        guard lease.endsOnDay == nil else { return .failure(.noticeAlreadyGiven) }
        lease.noticeGivenBy = side
        if lease.building.kind == .plot {
            let end = today + MarketCalendar.plotNoticeDays
            lease.endsOnDay = end
            lease.nextRentDueDay = min(lease.nextRentDueDay, end)
        } else {
            lease.endsOnDay = max(today + MarketCalendar.noticeDays, lease.termEndDay)
        }
        let other = side == .landlord ? lease.tenant : lease.landlord
        let notice = MarketNotice(recipient: other, kind: .leaseNoticeGiven, listingID: nil, leaseID: lease.id)
        return .success(MarketOutcome(state: state.replacing(lease), effects: [.leaseChanged(lease), .notice(notice)]))
    }

    public static func collectRent(state: MarketState, leaseID: Int, today: Int, tenantFunds: Double) -> Result<MarketOutcome, MarketError> {
        guard var lease = state.lease(leaseID) else { return .failure(.leaseNotFound) }
        guard today >= lease.nextRentDueDay else { return .failure(.rentNotDue) }
        var effects: [MarketEffect] = []
        let owed = CentRounding.cents(lease.arrears + lease.monthlyRent)
        let paid = CentRounding.cents(min(max(tenantFunds, 0), owed))
        if paid > 0 {
            effects.append(.money(MoneyMove(from: lease.tenant, to: lease.landlord, amount: paid, category: .rent)))
        }
        lease.arrears = CentRounding.cents(owed - paid)
        if lease.arrears == 0 {
            lease.missedPayments = 0
        } else {
            lease.missedPayments += 1
            effects.append(.notice(MarketNotice(recipient: lease.landlord, kind: .rentMissed, listingID: nil, leaseID: lease.id)))
        }
        lease.nextRentDueDay += MarketCalendar.monthDays
        effects.append(.leaseChanged(lease))
        return .success(MarketOutcome(state: state.replacing(lease), effects: effects))
    }

    public static func evict(state: MarketState, leaseID: Int, by party: OwnerRef) -> Result<MarketOutcome, MarketError> {
        guard let lease = state.lease(leaseID) else { return .failure(.leaseNotFound) }
        guard party == lease.landlord else { return .failure(.notALeaseParty) }
        guard lease.canBeEvicted else { return .failure(.evictionNotAllowed) }
        let notice = MarketNotice(recipient: lease.tenant, kind: .evicted, listingID: nil, leaseID: lease.id)
        return .success(MarketOutcome(state: state.removingLease(lease.id), effects: [.leaseEnded(lease, .evicted), .notice(notice)]))
    }

    public static func settleEnded(state: MarketState, today: Int) -> MarketOutcome {
        var next = state
        var effects: [MarketEffect] = []
        for lease in state.leases {
            guard let end = lease.endsOnDay, end <= today else { continue }
            next = next.removingLease(lease.id)
            effects.append(.leaseEnded(lease, .noticeElapsed))
            effects.append(.notice(MarketNotice(recipient: lease.landlord, kind: .leaseEnded, listingID: nil, leaseID: lease.id)))
            effects.append(.notice(MarketNotice(recipient: lease.tenant, kind: .leaseEnded, listingID: nil, leaseID: lease.id)))
        }
        return MarketOutcome(state: next, effects: effects)
    }
}
