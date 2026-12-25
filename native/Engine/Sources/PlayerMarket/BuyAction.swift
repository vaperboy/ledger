import GameCore

public enum BuyAction {
    public static func buy(state: MarketState, request: BuyRequest) -> Result<MarketOutcome, MarketError> {
        guard let listing = state.listing(request.listingID) else { return .failure(.listingNotFound) }
        guard request.today < listing.expiresOnDay, listing.quantity > 0 else { return .failure(.listingExpired) }
        guard request.buyer != listing.seller else { return .failure(.buyerIsSeller) }
        let quantity = request.quantity ?? listing.quantity
        let divisible = listing.kind == .goods
        guard quantity > 0, quantity <= listing.quantity, divisible || quantity == listing.quantity else { return .failure(.quantityUnavailable) }
        let reference = state.bandReference(for: listing, basePrice: request.basePrice)
        guard !request.bandChecked || PriceBand.contains(listing.unitPrice, reference: reference) else { return .failure(.priceOutsideBand(reference: reference)) }

        let price = CentRounding.cents(listing.unitPrice * Double(quantity))
        let units = divisible ? quantity : max(1, listing.assets.count)
        let quote = DeliveryPlanner.quote(kind: listing.kind, units: units, fromCountryCode: listing.countryCode, toCountryCode: request.buyerCountryCode, distance: request.regions.distance(from: listing.countryCode, to: request.buyerCountryCode), logistics: request.logistics, tariff: request.tariff, good: listing.good, unitPrice: listing.unitPrice)
        let shipping = quote?.shippingCost ?? 0
        let needed = CentRounding.cents(price + shipping)
        guard request.buyerFunds >= needed else { return .failure(.insufficientFunds(needed: needed)) }

        var sold = listing
        sold.quantity -= quantity
        var next = state.recording(TradeRecord(countryCode: listing.countryCode, subject: listing.subject, unitPrice: listing.perAssetPrice, day: request.today))
        next = sold.quantity > 0 ? next.replacing(sold) : next.removingListing(listing.id)

        var effects = SaleEffects.money(listing: listing, buyer: request.buyer, price: price, shipping: shipping)
        let transfer = SaleTransfer.apply(state: next, listing: listing, quantity: quantity, buyer: request.buyer, today: request.today)
        next = transfer.state
        effects += transfer.effects
        if let quote {
            effects.append(.deliveryScheduled(Delivery(
                listingID: listing.id,
                buyer: request.buyer,
                fromCountryCode: listing.countryCode,
                toCountryCode: request.buyerCountryCode,
                good: listing.good,
                quantity: quantity,
                assets: listing.assets,
                shippingCost: shipping,
                arrivesOnDay: request.today + quote.days,
                unitCost: (price + CentRounding.cents(shipping)) / Double(max(1, divisible ? quantity : 1))
            )))
        }
        effects.append(.notice(MarketNotice(recipient: listing.seller, kind: .sold, listingID: listing.id, leaseID: nil)))
        return .success(MarketOutcome(state: next, effects: effects, listingID: listing.id))
    }
}
