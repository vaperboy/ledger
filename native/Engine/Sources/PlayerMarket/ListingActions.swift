import GameCore

public enum ListingActions {
    public static func add(to state: inout MarketState, request: ListingRequest, today: Int, basePrice: Double) -> Result<Int, MarketError> {
        if let problem = ListingValidation.problem(in: request) { return .failure(.invalidListing(problem)) }
        let candidate = Listing(
            id: state.nextListingID,
            seller: request.seller,
            kind: request.kind,
            countryCode: request.countryCode,
            good: request.good,
            assets: request.assets,
            quantity: request.quantity,
            unitPrice: request.unitPrice,
            listedOnDay: today,
            expiresOnDay: today + MarketCalendar.listingDurationDays,
            leaseTermMonths: request.leaseTermMonths,
            bundle: request.bundle,
            ageYears: request.ageYears
        )
        if candidate.allAssets.contains(where: state.isListed) { return .failure(.alreadyListed) }
        if let failure = leaseConflict(state: state, listing: candidate) { return .failure(failure) }
        let reference = state.bandReference(for: candidate, basePrice: basePrice)
        guard !request.bandChecked || PriceBand.contains(candidate.unitPrice, reference: reference) else { return .failure(.priceOutsideBand(reference: reference)) }
        state.listings.append(candidate)
        state.nextListingID += 1
        return .success(candidate.id)
    }

    public static func list(state: MarketState, request: ListingRequest, today: Int, basePrice: Double) -> Result<MarketOutcome, MarketError> {
        var next = state
        switch add(to: &next, request: request, today: today, basePrice: basePrice) {
        case .failure(let error): return .failure(error)
        case .success(let id): return .success(MarketOutcome(state: next, listingID: id))
        }
    }

    public static func renewInPlace(_ state: inout MarketState, listingID: Int, by party: OwnerRef, today: Int) -> MarketError? {
        guard let index = state.listingIndex(listingID) else { return .listingNotFound }
        guard state.listings[index].seller == party else { return .notTheSeller }
        guard today < state.listings[index].expiresOnDay else { return .listingExpired }
        state.listings[index].expiresOnDay = today + MarketCalendar.listingDurationDays
        return nil
    }

    public static func renew(state: MarketState, listingID: Int, by party: OwnerRef, today: Int) -> Result<MarketOutcome, MarketError> {
        guard var listing = state.listing(listingID) else { return .failure(.listingNotFound) }
        guard listing.seller == party else { return .failure(.notTheSeller) }
        guard today < listing.expiresOnDay else { return .failure(.listingExpired) }
        listing.expiresOnDay = today + MarketCalendar.listingDurationDays
        return .success(MarketOutcome(state: state.replacing(listing), listingID: listing.id))
    }

    public static func withdraw(state: MarketState, listingID: Int, by party: OwnerRef) -> Result<MarketOutcome, MarketError> {
        guard let listing = state.listing(listingID) else { return .failure(.listingNotFound) }
        guard listing.seller == party else { return .failure(.notTheSeller) }
        return .success(MarketOutcome(state: state.removingListing(listingID), listingID: listingID))
    }

    public static func withdrawInPlace(_ state: inout MarketState, listingID: Int, by party: OwnerRef) -> MarketError? {
        guard let index = state.listingIndex(listingID) else { return .listingNotFound }
        guard state.listings[index].seller == party else { return .notTheSeller }
        state.listings.remove(at: index)
        return nil
    }

    public static func expire(state: MarketState, today: Int) -> MarketOutcome {
        var next = state
        var effects: [MarketEffect] = []
        for listing in state.listings where today >= listing.expiresOnDay {
            effects.append(.notice(MarketNotice(recipient: listing.seller, kind: .listingExpired, listingID: listing.id, leaseID: nil)))
        }
        next.listings.removeAll { today >= $0.expiresOnDay }
        return MarketOutcome(state: next, effects: effects)
    }

    private static func leaseConflict(state: MarketState, listing: Listing) -> MarketError? {
        if let bundle = listing.bundle {
            let heldBySeller = bundle.leaseIDs.allSatisfy { state.lease($0)?.tenant == listing.seller }
            return heldBySeller ? nil : .leaseNotHeldBySeller
        }
        guard listing.kind == .buildingForSale || listing.kind == .plot || listing.kind.isRent, let building = listing.assets.first,
              let lease = state.activeLease(on: building) else { return nil }
        if lease.tenant == listing.seller { return .tenantCannotList }
        return listing.kind.isRent ? .alreadyLeased : nil
    }
}

public extension ListingActions {
    static func addMirroredGoods(to state: inout MarketState, seller: OwnerRef, countryCode: String, good: GoodID, quantity: Int, unitPrice: Double, today: Int, expiresOnDay: Int) -> Int {
        let id = state.nextListingID
        state.listings.append(Listing(id: id, seller: seller, kind: .goods, countryCode: countryCode, good: good, assets: [], quantity: quantity, unitPrice: unitPrice,
                                      listedOnDay: today, expiresOnDay: expiresOnDay, leaseTermMonths: nil, bundle: nil))
        state.nextListingID += 1
        return id
    }
}
