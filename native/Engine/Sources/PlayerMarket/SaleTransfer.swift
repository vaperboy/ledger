import GameCore

enum SaleTransfer {
    static func apply(state: MarketState, listing: Listing, quantity: Int, buyer: OwnerRef, today: Int) -> (state: MarketState, effects: [MarketEffect]) {
        switch listing.kind {
        case .goods:
            guard let good = listing.good else { return (state, []) }
            let transfer = GoodsTransfer(good: good, quantity: quantity, countryCode: listing.countryCode, from: listing.seller, to: buyer)
            return (state, [.goodsTransferred(transfer)])
        case .equipmentOrVehicle, .plot:
            return (state, [assets(listing.assets, from: listing.seller, to: buyer)])
        case .buildingForSale:
            let moved = relandlord(state: state, buildings: listing.assets, from: listing.seller, to: buyer)
            return (moved.state, [assets(listing.assets, from: listing.seller, to: buyer)] + moved.effects)
        case .buildingForRent, .plotForRent:
            return startLease(state: state, listing: listing, tenant: buyer, today: today)
        case .wholeBusiness:
            return business(state: state, listing: listing, buyer: buyer)
        case .businessShare:
            return (state, [])
        }
    }

    private static func assets(_ refs: [AssetRef], from: OwnerRef, to: OwnerRef) -> MarketEffect {
        .assetsTransferred(AssetsTransfer(assets: refs, from: from, to: to))
    }

    private static func startLease(state: MarketState, listing: Listing, tenant: OwnerRef, today: Int) -> (state: MarketState, effects: [MarketEffect]) {
        guard let building = listing.assets.first else { return (state, []) }
        let lease = Lease(
            id: state.nextLeaseID,
            building: building,
            landlord: listing.seller,
            tenant: tenant,
            monthlyRent: listing.unitPrice,
            termMonths: listing.leaseTermMonths ?? 1,
            startDay: today,
            nextRentDueDay: today + MarketCalendar.monthDays,
            missedPayments: 0,
            noticeGivenBy: nil,
            endsOnDay: nil
        )
        var next = state
        next.leases.append(lease)
        next.nextLeaseID += 1
        return (next, [.leaseStarted(lease)])
    }

    private static func relandlord(state: MarketState, buildings: [AssetRef], from: OwnerRef, to: OwnerRef) -> (state: MarketState, effects: [MarketEffect]) {
        var next = state
        var effects: [MarketEffect] = []
        for lease in state.leases where buildings.contains(lease.building) && lease.landlord == from {
            var changed = lease
            changed.landlord = to
            next = next.replacing(changed)
            effects.append(.leaseChanged(changed))
            effects.append(.notice(MarketNotice(recipient: lease.tenant, kind: .leaseTransferred, listingID: nil, leaseID: lease.id)))
        }
        return (next, effects)
    }

    private static func business(state: MarketState, listing: Listing, buyer: OwnerRef) -> (state: MarketState, effects: [MarketEffect]) {
        guard let bundle = listing.bundle else { return (state, []) }
        let seller = listing.seller
        var effects: [MarketEffect] = [assets(bundle.movingAssets, from: seller, to: buyer)]
        var next = state
        for id in bundle.leaseIDs {
            guard var lease = next.lease(id), lease.tenant == seller else { continue }
            lease.tenant = buyer
            next = next.replacing(lease)
            effects.append(.leaseChanged(lease))
            effects.append(.notice(MarketNotice(recipient: lease.landlord, kind: .leaseTransferred, listingID: nil, leaseID: lease.id)))
        }
        let landlordMoves = relandlord(state: next, buildings: bundle.buildings, from: seller, to: buyer)
        next = landlordMoves.state
        effects += landlordMoves.effects
        if !bundle.loanIDs.isEmpty {
            effects.append(.loansRetained(owner: seller, loanIDs: bundle.loanIDs))
        }
        return (next, effects)
    }
}
