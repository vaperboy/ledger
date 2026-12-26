import Foundation
import GameCore
import Finance
import Businesses
import PlayerMarket

public struct MarketBuyQuote: Equatable, Sendable {
    public var listingID: Int
    public var quantity: Int
    public var goodsPrice: Double
    public var shipping: Double
    public var total: Double
    public var deliveryDays: Int
    public var isRent: Bool
    public var refusal: String?
    public var transferTax: Double = 0
    public var transferTaxRate: Double = 0
}

public struct MarketBusinessMoves: Equatable, Sendable {
    public var businessName: String
    public var buildings: [String]
    public var machines: [String]
    public var staffCount: Int
    public var leasedPremises: [String]
    public var loanCount: Int
    public var loanBalance: Double
}

public struct MarketDeliveryRow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var title: String
    public var quantity: Int
    public var fromCountryCode: String
    public var daysLeft: Int
    public var shipping: Double
    public var originCurrency: String
    public var homeCurrency: String
    public var exchangeRate: Double?
}

public struct MarketLeaseRow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var title: String
    public var counterpartName: String
    public var counterpartKind: SellerKind
    public var iAmTenant: Bool
    public var monthlyRent: Double
    public var termMonths: Int
    public var nextRentDueInDays: Int
    public var missedPayments: Int
    public var noticeGiven: Bool
    public var endsInDays: Int?
}

public extension GameEngine {
    var marketHomeCountryCode: String { state.homeCountryCode }

    var marketCountryChoices: [(code: String, name: String)] {
        data.countries.countries.map { (code: $0.code, name: $0.name) }.sorted { $0.name < $1.name }
    }

    func marketCountryName(_ code: String) -> String { data.countries[code]?.name ?? code }

    func marketBuyQuote(listingID: Int, quantity: Int? = nil) -> MarketBuyQuote? {
        if let remote = serverBusinessListing(localID: listingID) { return remoteBusinessQuote(remote, listingID: listingID) }
        guard let listing = state.marketWorld.market.listing(listingID) else { return nil }
        let catalog = MarketCatalog(state: state, data: data)
        let chosen = listing.kind == .goods ? min(max(1, quantity ?? 1), max(1, listing.quantity)) : listing.quantity
        let units = listing.kind == .goods ? chosen : max(1, listing.assets.count)
        let logistics = state.buyerLogistics(state.playerOwner, countryCode: state.homeCountryCode, catalog: catalog)
        let delivery = DeliveryPlanner.quote(kind: listing.kind, units: units, fromCountryCode: listing.countryCode, toCountryCode: state.homeCountryCode,
                                             distance: catalog.regions.distance(from: listing.countryCode, to: state.homeCountryCode), logistics: logistics, tariff: catalog.tariff, good: listing.good, unitPrice: listing.unitPrice)
        let price = CentRounding.cents(listing.unitPrice * Double(chosen))
        let shipping = delivery?.shippingCost ?? 0
        var trial = self
        trial.approveServerAction(listingID: listingID)
        if serverListingID(forLocal: listingID) != nil { trial.update { s, _, _ in Ledger.move(&s, CentRounding.cents(price + shipping), why: "Online account") } }
        let attempt = trial.buyFromMarket(listingID: listingID, quantity: listing.kind == .goods ? chosen : nil)
        var refusal: String?
        if case .refused(let text) = attempt { refusal = text }
        return MarketBuyQuote(listingID: listingID, quantity: chosen, goodsPrice: price, shipping: shipping, total: CentRounding.cents(price + shipping),
                              deliveryDays: delivery?.days ?? 0, isRent: listing.kind.isRent, refusal: refusal)
    }

    var marketFeeRate: Double { SaleFee.rate }

    func businessListingID(companyID: Int) -> Int? { state.businessListingsLive.first { $0.companyID == companyID }?.listingID }

    var marketListingDays: Int { MarketCalendar.listingDurationDays }

    func marketSaleFee(on price: Double) -> Double { SaleFee.onSale(of: price) }

    func marketListingRow(_ listingID: Int) -> MarketListingRow? {
        if let remote = serverBusinessListing(localID: listingID) { return remoteBusinessRow(remote) }
        let catalog = MarketCatalog(state: state, data: data)
        let logistics = state.buyerLogistics(state.playerOwner, countryCode: state.homeCountryCode, catalog: catalog)
        let world = state.marketWorld
        return world.market.listing(listingID).flatMap { state.marketRow($0, world: world, catalog: catalog, logistics: logistics) }
    }

    func marketSellMoves(companyID: Int) -> MarketBusinessMoves? {
        guard let company = state.company(companyID) else { return nil }
        return marketMoves(of: state.businessBundle(companyID), name: company.name)
    }

    func marketBusinessMoves(listingID: Int) -> MarketBusinessMoves? {
        let world = state.marketWorld
        guard let listing = world.market.listing(listingID), let bundle = listing.bundle else { return nil }
        return marketMoves(of: bundle, name: world.businessListings[listingID].flatMap { state.company($0)?.name } ?? "A business")
    }

    private func marketMoves(of bundle: BusinessBundle, name: String) -> MarketBusinessMoves {
        let catalog = MarketCatalog(state: state, data: data)
        let loans = state.loans.filter { bundle.loanIDs.contains($0.id) }
        let machines = bundle.equipment.map { ref in
            state.marketMachineKey(ref).map { catalog.modelName($0.rawValue) } ?? "Machine"
        }
        return MarketBusinessMoves(
            businessName: name,
            buildings: bundle.buildings.map { state.holdings.record($0).map(state.marketPropertyTitle) ?? "Building" },
            machines: machines,
            staffCount: bundle.staffContracts.count,
            leasedPremises: bundle.leaseIDs.compactMap { id in state.leases.first { $0.id == id }.flatMap { state.holdings.record($0.building) }.map(state.marketPropertyTitle) },
            loanCount: loans.count,
            loanBalance: loans.reduce(0) { $0 + $1.balance }
        )
    }

    func marketDeliveries() -> [MarketDeliveryRow] {
        let catalog = MarketCatalog(state: state, data: data)
        let today = state.marketToday
        return state.marketWorld.deliveries.enumerated().filter { $0.element.buyer == state.playerOwner }.map { index, delivery in
            let title: String
            if let good = delivery.good, delivery.assets.isEmpty {
                title = catalog.production.good(good)?.name ?? good.rawValue
            } else if let ref = delivery.assets.first, let key = state.marketMachineKey(ref) {
                title = catalog.modelName(key.rawValue)
            } else {
                title = "Delivery"
            }
            return MarketDeliveryRow(id: index, title: title, quantity: delivery.quantity, fromCountryCode: delivery.fromCountryCode, daysLeft: max(0, delivery.arrivesOnDay - today), shipping: delivery.shippingCost,
                                     originCurrency: data.countries[delivery.fromCountryCode]?.currencyCode ?? "", homeCurrency: data.countries[state.homeCountryCode]?.currencyCode ?? "",
                                     exchangeRate: delivery.exchangeRate)
        }.sorted { ($0.daysLeft, $0.id) < ($1.daysLeft, $1.id) }
    }

    func marketLeases() -> [MarketLeaseRow] {
        let catalog = MarketCatalog(state: state, data: data)
        let today = state.marketToday
        let me = state.playerOwner
        return state.leases.filter { ($0.tenant == me || $0.landlord == me) && !HomeLeases.isPlayerTenant($0.tenant) }.map { lease in
            let tenant = lease.tenant == me
            let other = tenant ? lease.landlord : lease.tenant
            let title = state.holdings.record(lease.building).map(state.marketPropertyTitle) ?? "Property"
            return MarketLeaseRow(id: lease.id, title: title, counterpartName: state.marketSellerName(other, role: .land, catalog: catalog),
                                  counterpartKind: state.sellerKind(other),
                                  iAmTenant: tenant, monthlyRent: lease.monthlyRent, termMonths: lease.termMonths, nextRentDueInDays: max(0, lease.nextRentDueDay - today),
                                  missedPayments: lease.missedPayments, noticeGiven: lease.noticeGivenBy != nil, endsInDays: lease.endsOnDay.map { max(0, $0 - today) })
        }.sorted { $0.id < $1.id }
    }
}
