import Foundation
import GameCore
import Businesses
import Countries

public struct PremisesLookChoice: Equatable, Sendable, Identifiable {
    public var item: PremisesLookItem
    public var price: Double
    public var owned: Bool
    public var chosen: Bool
    public var seats: Int
    public var weeksLeft: Int
    public var id: String { item.id }

    public init(item: PremisesLookItem, price: Double, owned: Bool, chosen: Bool, seats: Int, weeksLeft: Int) {
        self.item = item
        self.price = price
        self.owned = owned
        self.chosen = chosen
        self.seats = seats
        self.weeksLeft = weeksLeft
    }
}

public struct PremisesLookRead: Equatable, Sendable {
    public var building: AssetRef
    public var country: String
    public var rented: Bool
    public var placeID: String?
    public var look: PremisesLook
    public var choices: [PremisesLookChoice]
}

public struct PremisesLookShown: Equatable, Sendable {
    public var wall: PremisesLookItem?
    public var roof: PremisesLookItem?
    public var tables: PremisesLookItem?
    public var plants: PremisesLookItem?
    public var lights: PremisesLookItem?
    public var scene: PremisesScene
    public var autoLights: Bool
    public var followSeason: Bool

    public init(look: PremisesLook, week: Int) {
        wall = look.item(.wall, week: week).flatMap(PremisesLooks.item)
        roof = look.item(.roof, week: week).flatMap(PremisesLooks.item)
        tables = look.item(.tables, week: week).flatMap(PremisesLooks.item)
        plants = look.item(.plants, week: week).flatMap(PremisesLooks.item)
        lights = look.item(.lights, week: week).flatMap(PremisesLooks.item)
        scene = look.scene
        autoLights = look.autoLights
        followSeason = look.followSeason
    }

    public func decorations(month: Int) -> [String] { PremisesSeason.decorations(scene: scene, followSeason: followSeason, month: month) }

    public func lit(evening: Bool) -> Bool { autoLights ? evening : scene == .evening }
}

public extension GameEngine {
    func premisesLookRead(companyID: Int, styles: Set<String> = []) -> PremisesLookRead? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type], let record = state.premisesRecord(ofBusiness: companyID) else { return nil }
        let premises = state.premises(of: record)
        guard premises.hasPlace else { return nil }
        let country: String = state.countryCode(ofBuilding: record, fallback: co.countryCode)
        let look = PremisesLooks.look(record)
        let currency = currency(for: co)
        let week = state.week
        let choices = PremisesLooks.items.filter { !$0.slot.isPlotOnly && $0.fits(country: country) }.map { item in
            PremisesLookChoice(item: item, price: PremisesLooks.price(item, squareMetres: premises.squareMetres, currency: currency, inflation: state.economy.inflationIndex),
                               owned: item.isSpecial ? styles.contains(item.id) : look.owned.contains(item.id), chosen: look.chosen[item.slot.rawValue] == item.id,
                               seats: PremisesLooks.givesSeats(bd) ? item.seats ?? 0 : 0, weeksLeft: look.weeksLeft(item.id, week: week))
        }
        return PremisesLookRead(building: record.ref, country: country, rented: premises.isRented, placeID: state.cityPlaceID(of: record.ref), look: look, choices: choices)
    }

    func cityLookShares(in read: CityMapRead) -> [String: [String: String]] {
        var changed: [String: [String: String]] = [:]
        for found in read.places where found.status == .mine {
            var chosen: [String: String] = [:]
            if let ref = state.cityRecord(placeID: found.id)?.ref, let record = state.holdings.record(ref), record.detail[BuildingDetail.look] != nil {
                let look = PremisesLooks.look(record)
                for slot in [PremisesLookSlot.wall, .roof, .tables, .plants, .lights] { chosen[slot.rawValue] = look.item(slot, week: state.week) }
            }
            if chosen != (found.holder?.look ?? [:]) { changed[found.id] = chosen }
        }
        return changed
    }

    func premisesLook(of ref: AssetRef) -> PremisesLookShown? {
        guard let record = state.holdings.record(ref), record.detail[BuildingDetail.look] != nil else { return nil }
        return PremisesLookShown(look: PremisesLooks.look(record), week: state.week)
    }

    @discardableResult
    mutating func usePremisesLook(companyID: Int, itemID: String, styles: Set<String> = []) -> SettingResult {
        guard let read = premisesLookRead(companyID: companyID, styles: styles) else { return .refused("This business has no building.") }
        guard let choice = read.choices.first(where: { $0.id == itemID }) else { return .refused("That does not fit this country.") }
        if choice.chosen { return .unchanged }
        if choice.item.isSpecial && !choice.owned { return .refused("Get this style first.") }
        if !choice.owned && state.cash < choice.price { return .refused("Not enough cash.") }
        return applySetting(probe: { $0.premisesLookSnapshot(read.building) }) { s, _, _ in
            guard let record = s.holdings.record(read.building) else { return }
            var look = PremisesLooks.look(record)
            let slot = choice.item.slot.rawValue
            let standing = look.item(choice.item.slot, week: s.week)
            if !choice.owned && !choice.item.isSpecial {
                CompanySetup.payFitOut(&s, companyID: companyID, amount: choice.price, added: true)
                s.addBuildingSpend(read.building, choice.price)
                look.owned.append(itemID)
                if choice.item.buildWeeks > 0 { look.ready[itemID] = s.week + choice.item.buildWeeks }
            } else if choice.item.isSpecial && !look.owned.contains(itemID) {
                look.owned.append(itemID)
                if choice.item.buildWeeks > 0 { look.ready[itemID] = s.week + choice.item.buildWeeks }
            }
            look.before[slot] = standing
            look.chosen[slot] = itemID
            s.setBuildingDetail(read.building, BuildingDetail.look, JSONValue(encoding: look))
        }
    }

    @discardableResult
    mutating func clearPremisesLook(companyID: Int, slot: PremisesLookSlot) -> SettingResult {
        changePremisesLook(companyID: companyID) { look in
            look.chosen[slot.rawValue] = nil
            look.before[slot.rawValue] = nil
        }
    }

    @discardableResult
    mutating func setPremisesScene(companyID: Int, scene: PremisesScene, autoLights: Bool, followSeason: Bool) -> SettingResult {
        changePremisesLook(companyID: companyID) { look in
            look.scene = scene
            look.autoLights = autoLights
            look.followSeason = followSeason
        }
    }

    private mutating func changePremisesLook(companyID: Int, _ change: (inout PremisesLook) -> Void) -> SettingResult {
        guard let record = state.premisesRecord(ofBusiness: companyID) else { return .refused("This business has no building.") }
        var look = PremisesLooks.look(record)
        change(&look)
        if look == PremisesLooks.look(record) { return .unchanged }
        let kept = look
        return applySetting(probe: { $0.premisesLookSnapshot(record.ref) }) { s, _, _ in
            s.setBuildingDetail(record.ref, BuildingDetail.look, JSONValue(encoding: kept))
        }
    }
}

extension GameState {
    func premisesLookSnapshot(_ ref: AssetRef) -> JSONValue {
        holdings.record(ref)?.detail[BuildingDetail.look] ?? .null
    }
}
