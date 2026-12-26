import Foundation
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket

public extension GameEngine {
    nonisolated(unsafe) package static var debugToolsEnabled: Bool = {
        #if DEBUG
        return true
        #else
        return ProcessInfo.processInfo.environment["LEDGER_DEBUG_TOOLS"] == "1"
        #endif
    }()

    package enum DebugError: Error, Equatable { case debugToolsOff }

    static func showcase(seed: Int = 2026, days: Int = 120, wealthy: Bool = false, board: Bool = false, extraTrades: [String] = []) throws -> GameEngine {
        guard debugToolsEnabled else { throw DebugError.debugToolsOff }
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Alex", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Showcase funds") }
        for trade in ["cafe", "gym"] + extraTrades {
            _ = e.startCompany(tradeID: trade, cityID: e.state.player.cityID)
        }
        if wealthy { let extra = e.luxuryGateThreshold * 1.5; e.update { s, _, _ in Ledger.move(&s, extra, why: "Showcase funds") } }
        for company in e.state.companies {
            for choice in e.salesItemChoices(companyID: company.id) where !choice.isOffered {
                _ = e.setItemOffered(companyID: company.id, itemID: choice.id, on: true)
            }
        }
        e.resetHistory()
        for day in 0..<days {
            if day % 7 == 0 { for company in e.state.companies { e.markOwnerAction(company.id) } }
            for outlook in e.supplyAlerts() { e.orderShortSupplies(companyID: outlook.companyID) }
            e.nextDay()
            e.payTaxBillIfAffordable()
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            if e.state.isGameOver { break }
        }
        if board { e.addShowcaseBoard() }
        e.addShowcaseRental()
        return e
    }

    mutating func setShowcaseLevel(_ level: Int) {
        let target: Int = min(max(level, 1), LevelCurve.maxLevel)
        update { s, _, _ in
            var v: JSONValue = s.rest["lvl"] ?? .object([:])
            v["xp"] = .number(Double(max(LevelCurve.threshold(target), LevelCurve.xp(s))))
            s.rest["lvl"] = v
            for r in FeatureUnlocks.table where r.level <= target { UnlockNotices.markSeen(&s, id: LevelGates.noticeID(r.feature)) }
            _ = Celebrations.take(&s)
        }
    }

    mutating func addShowcaseRental() {
        guard let cafe = state.companies.first(where: { $0.type == "cafe" }), let trade = data.catalog[cafe.type],
              let kind = PlaceMarket.placeKind(cafe, trade), let country = data.countries[cafe.countryCode] else { return }
        let offered = ComputerLandlords.offers(state, cityID: cafe.cityID, countryCode: cafe.countryCode, kind: kind,
                                               wantedSquareMetres: 60, tables: data.catalog.tables, country: country)
        guard offered.count > 1, let premises = data.catalog.tables.premises[kind] else { return }
        var place = offered[1]
        let squareMetres = place.detail[BuildingDetail.squareMetres]?.double ?? 0
        place.detail[BuildingDetail.value] = .number(CentRounding.cents(squareMetres * premises.pricePerM2))
        update { s, d, _ in
            if !s.holdings.contains(place.ref) { try? s.holdings.add(place) }
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            let value = s.marketAssetValue(place.ref)
            _ = s.marketList(ListingRequest(seller: place.owner, kind: .buildingForRent, countryCode: cafe.countryCode, assets: [place.ref],
                                            unitPrice: CentRounding.cents(value * MarketCatalog.fairRentShare), leaseTermMonths: 12),
                             world: &world, catalog: catalog)
            s.marketWorld = world
        }
    }

    mutating func addShowcaseBoard() {
        guard let id = state.companies.first(where: { $0.type == "cafe" })?.id else { return }
        update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set(CompanyKey.shareholders, .array([.object(["name": "Ann Partner", "pct": 15, "in": 0, "k27": "quiet", "sat": 60, "w0": 0])]))
            s.companies[i].ownership = 85
        }
    }

    @discardableResult
    mutating func addShowcaseEmpire() -> [String] {
        guard GameEngine.debugToolsEnabled else { return ["debug tools off"] }
        var missing: [String] = []
        let city = state.player.cityID
        if let cafe = state.companies.first(where: { $0.type == "cafe" })?.id {
            let terms = VolumeContracts.Terms(name: "Office coffee", customer: "Northgate Offices", units: 3, discount: 0.1, weeks: 13, paymentWeeks: 4, reliability: 0.95)
            if signContract(companyID: cafe, terms: terms) == nil { missing.append("contract") }
        } else {
            missing.append("cafe")
        }
        if let gym = state.companies.first(where: { $0.type == "gym" })?.id {
            if startFranchise(companyID: gym) == nil { missing.append("franchise") }
        } else {
            missing.append("franchise")
        }
        for trade in ["cardealer", "bakery"] {
            if case .success(let id) = startCompany(tradeID: trade, cityID: city) {
                update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            } else {
                missing.append(trade)
            }
        }
        if let bakery = state.companies.first(where: { $0.type == "bakery" })?.id {
            let price = jvFairPrice(companyID: bakery, pct: 30)
            if case .sent(let inv) = jvInvite(companyID: bakery, playerID: "pl-a", name: "Ingrid Solheim", linkKey: "pl-a", pct: 30, price: price, myLinkKeys: ["me-1"]) {
                if jvRespond(companyID: bakery, inviteID: inv, accept: true) != nil { missing.append("joint venture answer") }
            } else {
                missing.append("joint venture")
            }
        }
        for _ in 0..<14 {
            for outlook in supplyAlerts() { orderShortSupplies(companyID: outlook.companyID) }
            nextDay()
            for m in openDecisions where m.actionID.hasPrefix("pay29") { answer(messageID: m.id, option: 0) }
        }
        return missing
    }
}

public extension GameEngine {
    mutating func seedShowcaseSupplies() {
        guard let cafe = state.companies.first(where: { $0.type == "cafe" }) else { return }
        let goods = supplierGoods(companyID: cafe.id).filter { !$0.isService }.map(\.good)
        let sellers: [(name: String, share: Double)] = [("Showcase player Mia", 0.88), ("Showcase player Noah", 0.95)]
        var listings: [ServerGoodsListing] = []
        for good in goods {
            guard let asked = supplierOffers(companyID: cafe.id, good: good).first(where: { $0.source == .government })?.listedPrice else { continue }
            for (n, seller) in sellers.enumerated() {
                listings.append(ServerGoodsListing(serverID: "showcase-\(good.rawValue)-\(n)", sellerName: seller.name, mine: false, countryCode: cafe.countryCode,
                                                   good: good.rawValue, quantity: 100_000, unitPrice: asked * seller.share, daysLeft: 5))
            }
        }
        setPlayerDealsOpen(true)
        mirrorServerGoods(listings)
        update { s, _, _ in
            for lot in s.holdings.held(by: s.playerOwner, kind: .stockLot) where lot.detail[MarketStockDetail.business]?.int == cafe.id { _ = try? s.holdings.remove(lot.ref) }
            var world = s.marketWorld
            world.deliveries.removeAll { $0.forBusiness == cafe.id }
            s.marketWorld = world
        }
    }
}
