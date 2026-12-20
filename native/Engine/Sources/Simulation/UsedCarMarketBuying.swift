import Countries
import Foundation
import GameCore
import Businesses
import PlayerMarket

enum UsedCarMarketBuying {
    static func run(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        guard s.companies.indices.contains(i), let bd = data.catalog[s.companies[i].type], bd.id == UsedCarDealer.tradeID,
              let buyer = UsedCarDealer.autoBuyer(s, s.companies[i], bd) else { return }
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        s.supplyUsedVehicles(world: &world, catalog: catalog, countryCode: s.companies[i].countryCode)
        var lines: [String] = []
        var skipped: Set<Int> = []
        while lines.count < buyer.perWeek, UsedCarDealer.yardWantsMore(s, s.companies[i], bd, data: data) {
            guard let pick = s.bestYardOffer(companyIndex: i, skipping: skipped, world: world, catalog: catalog) else { break }
            skipped.insert(pick.listing.id)
            guard s.cash > pick.listing.unitPrice * 1.4 else { continue }
            guard let line = s.buyYardCar(companyIndex: i, pick: pick, buyer: buyer.who, world: &world, catalog: catalog) else { continue }
            lines.append(line)
        }
        s.marketWorld = world
        guard !lines.isEmpty else { return }
        let co = s.companies[i]
        let name: String = buyer.who == "mgr" ? (co.managerID.flatMap { s.people[$0]?.name } ?? "Your manager") : (Int(buyer.who).flatMap { s.people[$0]?.name } ?? "Your buyer")
        s.addMessage(kind: "info", from: name, title: "\(name) bought \(lines.count) \(lines.count == 1 ? "car" : "cars") for the yard", body: lines.joined(separator: "\n"), companyID: co.id, tone: "n")
    }
}

struct YardOffer {
    var listing: Listing
    var fair: Double
}

extension GameState {
    fileprivate func bestYardOffer(companyIndex i: Int, skipping: Set<Int>, world: MarketWorld, catalog: MarketCatalog) -> YardOffer? {
        let code = companies[i].countryCode
        let today = marketToday
        var best: YardOffer?
        for listing in world.market.listings where listing.kind == .equipmentOrVehicle && listing.countryCode == code && listing.seller != playerOwner && listing.isLive(on: today) && !skipping.contains(listing.id) {
            guard let key = listing.good?.rawValue, key.hasPrefix("veh."), let ref = listing.assets.first, holdings.record(ref) != nil,
                  (holdings.record(ref)?.detail[MarketHoldingDetail.arrival]?.int ?? 0) <= today, let base = catalog.modelBase(key, countryCode: code) else { continue }
            let fair = world.market.referencePrice(countryCode: code, subject: .model(key), basePrice: base, ageYears: listing.ageYears)
            guard fair > 0, listing.unitPrice / fair <= 1.04 else { continue }
            if best == nil || listing.unitPrice / fair < best!.listing.unitPrice / best!.fair { best = YardOffer(listing: listing, fair: fair) }
        }
        return best
    }

    fileprivate mutating func buyYardCar(companyIndex i: Int, pick: YardOffer, buyer: String, world: inout MarketWorld, catalog: MarketCatalog) -> String? {
        guard let ref = pick.listing.assets.first, let record = holdings.record(ref) else { return nil }
        let code = companies[i].countryCode
        let paid = pick.listing.unitPrice
        guard case .success = marketBuy(listingID: pick.listing.id, buyer: playerOwner, quantity: nil, buyerCountryCode: code, world: &world, catalog: catalog) else { return nil }
        world.deliveries.removeAll { $0.assets.contains(ref) }
        let model = record.detail["model"]?.string ?? ""
        let wear = max(0, 1 - (record.detail["cond"]?.double ?? 0.9))
        let car = UsedCarDealer.YardCar(title: record.detail["name"]?.string ?? catalog.modelName(pick.listing.good?.rawValue ?? ""), family: catalog.data.catalog.tables.vehicles[model]?.kind ?? "car",
                                        fair: pick.fair, wear: wear, visibleWear: wear, kilometres: record.detail["km"]?.int ?? 0)
        try? holdings.remove(ref)
        guard UsedCarDealer.addStock(&self, companyIndex: i, car: car, price: paid, by: buyer, alreadyPaid: true) else { return nil }
        let currency = World(state: self, data: catalog.data).currency(companies[i])
        return "\(car.title): paid \(currency.amount(paid)), about \(Figures.percent(1 - paid / pick.fair, decimals: 0)) under what it is worth. Check it in the yard."
    }
}
