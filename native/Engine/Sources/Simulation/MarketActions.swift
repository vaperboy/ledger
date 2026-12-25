import Foundation
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket

public extension GameEngine {

    func premisesListings(companyID: Int) -> [CompanySetup.Listing] {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return [] }
        return CompanySetup.listings(for: co, bd, World(state: state, data: data))
    }

    func premisesTerms(companyID: Int, listing: CompanySetup.Listing) -> CompanySetup.PremisesTerms? {
        guard let co = state.company(companyID) else { return nil }
        return CompanySetup.premisesTerms(co, listing, data: data, world: World(state: state, data: data))
    }

    @discardableResult
    mutating func takePremises(companyID: Int, listing: CompanySetup.Listing, buy: Bool = false) -> CompanySetup.PremisesResult {
        var r = CompanySetup.PremisesResult.bad
        update { s, d, _ in r = CompanySetup.setPremises(&s, companyID: companyID, listing: listing, buy: buy, data: d) }
        return r
    }

    func equipmentNeeds(companyID: Int) -> [EquipmentMarket.Need] {
        guard let co = state.company(companyID) else { return [] }
        let eq: Double = state.equipmentRecords(of: co.id).object.values.reduce(0) { $0 + $1["n"].double }
        let key = "\(companyID)|\(state.week)|\(state.day)|\(state.cash)|\(eq)|\(state.vehicles(of: co.id).count)|\(state.leasedEquipment(of: co.id).object.count)|\(state.equipmentUnits(of: co.id).object.count)|\(co.value("sub").object.count)|\(co.value("sw").object.count)"
        if let hit = needsMemo.get(companyID, key) { return hit }
        let list = EquipmentMarket.needs(state, companyID: companyID, data: data)
        needsMemo.set(companyID, key, list)
        return list
    }
    func ownedEquipment(companyID: Int) -> [EquipmentMarket.Owned] {
        readMemo.value(stateStamp, "ownedEquipment|\(companyID)") { ownedEquipmentFresh(companyID: companyID) }
    }

    private func ownedEquipmentFresh(companyID: Int) -> [EquipmentMarket.Owned] {
        let owned = EquipmentMarket.owned(state, companyID: companyID, data: data)
        let market = state.marketWorld.market
        let reserved = state.holdings.used(by: companyID).filter { ($0.ref.kind == .equipment || $0.ref.kind == .vehicle) && market.isListed($0.ref) }
        guard !reserved.isEmpty else { return owned }
        return owned.compactMap { line -> EquipmentMarket.Owned? in
            var line = line
            for record in reserved {
                if record.ref.kind == .vehicle {
                    guard let index = line.vehicles.firstIndex(where: { $0.id == record.ref.id }) else { continue }
                    line.bookValue -= line.vehicles[index].bookValue
                    line.vehicles.remove(at: index)
                    line.count -= 1
                } else if record.detail[MachineDetail.line]?.string == line.equipmentID {
                    let unit = record.detail[MachineDetail.unit]?.int ?? record.ref.id
                    line.units.removeAll { $0.id == unit }
                    line.bookValue -= record.detail[MachineDetail.bookValue]?.double ?? 0
                    line.count -= 1
                }
            }
            return line.count + line.leasedCount > 0 ? line : nil
        }
    }
    func fleetRunningCosts(companyID: Int) -> VehicleRunning.FleetCosts { VehicleRunning.fleetCosts(state, companyID: companyID, data: data) }
    func equipmentPrice(companyID: Int, equipmentID: String) -> Double {
        guard let co = state.company(companyID), let e = data.catalog[co.type]?.allEquipment.first(where: { $0.id == equipmentID }) else { return 0 }
        return CompanySetup.equipmentPrice(e, company: co, World(state: state, data: data))
    }

    @discardableResult
    mutating func buyEquipmentItem(companyID: Int, equipmentID: String, quantity: Int = 1) -> EquipmentMarket.Result {
        holdingBigPurchaseDuringGrace(refused: .notPossible) { engine in
            var r = EquipmentMarket.Result.notPossible
            engine.update { s, d, _ in
                guard let co = s.company(companyID), let e = d.catalog[co.type]?.allEquipment.first(where: { $0.id == equipmentID }) else { return }
                let price = CompanySetup.equipmentPrice(e, company: co, World(state: s, data: d)) * Double(quantity)
                if s.cash < price { r = .notEnoughCash; return }
                r = CompanySetup.buyEquipment(&s, companyID: companyID, equipmentID: equipmentID, quantity: Double(quantity), data: d) ? .ok : .notPossible
            }
            return r
        }
    }

    @discardableResult
    mutating func sellEquipmentUnit(companyID: Int, equipmentID: String, unitID: Int) -> MarketActionResult {
        guard let ref = state.machines(ofBusiness: companyID, line: equipmentID).first(where: { $0.detail[MachineDetail.unit]?.int == unitID })?.ref else { return .refused("That machine is gone.") }
        return listCompanyMachine(companyID: companyID, asset: ref)
    }

    @discardableResult
    mutating func takeEquipmentUnitOutOfUse(companyID: Int, equipmentID: String, unitID: Int) -> MarketActionResult {
        guard let ref = state.machines(ofBusiness: companyID, line: equipmentID).first(where: { $0.detail[MachineDetail.unit]?.int == unitID })?.ref else { return .refused("That machine is gone.") }
        return detachFromBusiness(ref)
    }

    @discardableResult
    mutating func takeVehicleOutOfUse(companyID: Int, vehicleID: Int) -> MarketActionResult {
        let ref = AssetRef(kind: .vehicle, id: vehicleID)
        guard let record = state.holdings.record(ref), record.usedBy == companyID else { return .refused("That vehicle is gone.") }
        if record.detail["mode"]?.string == "lease" { return .refused("A leased vehicle goes back to the lessor.") }
        if record.detail["perk"] != nil { return .refused("A company car perk stays with the company.") }
        return detachFromBusiness(ref)
    }

    @discardableResult
    mutating func sellAllEquipment(companyID: Int, equipmentID: String) -> MarketActionResult {
        var result = MarketActionResult.refused("That machine is gone.")
        for record in state.machines(ofBusiness: companyID, line: equipmentID) {
            let each = listCompanyMachine(companyID: companyID, asset: record.ref)
            if !result.isRefused && each.isRefused { continue }
            result = each
        }
        return result
    }

    @discardableResult
    mutating func sellVehicle(companyID: Int, vehicleID: Int) -> MarketActionResult {
        listCompanyMachine(companyID: companyID, asset: AssetRef(kind: .vehicle, id: vehicleID))
    }

    @discardableResult
    private mutating func listCompanyMachine(companyID: Int, asset: AssetRef) -> MarketActionResult {
        var result = MarketActionResult.refused("That machine is gone.")
        update { s, d, _ in
            if let why = PublicRules.restriction(s, companyID: companyID, change: .sellAssets) { s.note(why, tone: "n", companyID: companyID); result = .refused(why); return }
            guard let record = s.holdings.record(asset), record.usedBy == companyID, let key = s.tagMachineModel(asset)?.rawValue else { return }
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            let code = s.company(companyID)?.countryCode ?? s.homeCountryCode
            guard let base = catalog.modelBase(key, countryCode: code) else { return }
            let price = CentRounding.cents(world.market.referencePrice(countryCode: code, subject: .model(key), basePrice: base, ageYears: s.marketAgeYears(asset)))
            if let error = s.detachMarketAsset(asset) { result = .refused(error.refusalText); return }
            switch s.marketList(ListingRequest(seller: s.playerOwner, kind: .equipmentOrVehicle, countryCode: code, assets: [asset], unitPrice: price), world: &world, catalog: catalog) {
            case .success(let id): result = .done(listingID: id)
            case .failure(let error): result = .refused(error.refusalText)
            }
            s.marketWorld = world
        }
        return result
    }
    @discardableResult
    mutating func endEquipmentLease(companyID: Int, equipmentID: String) -> Bool {
        var ok = false
        update { s, _, _ in ok = EquipmentMarket.endLease(&s, companyID: companyID, equipmentID: equipmentID) }
        return ok
    }
    func managerOrdersServices(companyID: Int) -> Bool { state.company(companyID).map { ManagerModel.ordersServices($0) } ?? false }
    mutating func setManagerOrdersServices(companyID: Int, on: Bool) { update { s, _, _ in ManagerModel.setOrdersServices(&s, companyID: companyID, on: on) } }
    @discardableResult
    mutating func serviceEquipment(companyID: Int, equipmentID: String) -> EquipmentMarket.Result {
        var r = EquipmentMarket.Result.notPossible
        update { s, d, _ in r = EquipmentMarket.serviceAll(&s, companyID: companyID, equipmentID: equipmentID, data: d) }
        return r
    }

    var luxuryPieces: [Luxury.Piece] { Luxury.pieces(state) }
    var luxuryValue: Double { Luxury.personalValue(state) }
    func luxuryCompanies(itemID: String) -> [Company] { Luxury.companiesThatCanBuy(state, itemID: itemID) }

    @discardableResult
    mutating func buyLuxury(itemID: String) -> Luxury.Result {
        holdingBigPurchaseDuringGrace(refused: .notPossible) { engine in
            var r = Luxury.Result.unknownItem
            engine.update { s, _, _ in r = Luxury.buy(&s, itemID: itemID) }
            return r
        }
    }
    @discardableResult
    mutating func buyLuxury(itemID: String, throughCompany companyID: Int) -> Luxury.Result {
        holdingBigPurchaseDuringGrace(refused: .notPossible) { engine in
            var r = Luxury.Result.notPossible
            engine.update { s, _, _ in r = Luxury.buyThroughCompany(&s, itemID: itemID, companyID: companyID) }
            return r
        }
    }
    @discardableResult
    mutating func sellLuxury(pieceID: Int) -> Double {
        guard !museumShows(HomeKey.luxury(pieceID)) else { return 0 }
        var v = 0.0
        update { s, _, _ in v = Luxury.sell(&s, pieceID: pieceID) }
        return v
    }
    mutating func setLuxuryUse(pieceID: Int, use: String?) { update { s, _, _ in Luxury.setUse(&s, pieceID: pieceID, use: use) } }
    mutating func setCastleOpen(pieceID: Int, open: Bool) { update { s, _, _ in Luxury.setCastleMode(&s, pieceID: pieceID, open: open) } }
    @discardableResult
    mutating func hostIslandRetreat() -> Luxury.EstateResult {
        var r = Luxury.EstateResult.none
        update { s, _, ctx in r = Luxury.hostRetreat(&s, currency: ctx.homeCurrency(s)) }
        return r
    }
    @discardableResult
    mutating func takeWeekOffOnIsland() -> Luxury.EstateResult {
        var r = Luxury.EstateResult.none
        update { s, _, _ in r = Luxury.takeWeekOff(&s) }
        return r
    }
}
