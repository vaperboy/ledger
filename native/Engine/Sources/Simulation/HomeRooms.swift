import Foundation
import GameCore
import Countries
import Businesses
import Finance

public struct HomeThing: Identifiable, Equatable, Sendable {
    public var id: String
    public var kind: HomeItemKind
    public var title: String
    public var value: Double
    public var paid: Double
    public var artItemID: String
    public var ageYears: Double
    public var homeID: String?
    public var room: HomeRoomID?
}

public struct HomeStyleChoice: Identifiable, Equatable, Sendable {
    public var style: HomeStyle
    public var price: Double
    public var owned: Bool
    public var selected: Bool
    public var id: String { style.slot.rawValue + "." + style.id }
}

public struct HomeRoomRead: Equatable, Sendable {
    public var room: HomeRoomID
    public var chosen: [HomeStyleSlot: String]
    public var choices: [HomeStyleSlot: [HomeStyleChoice]]
    public var things: [HomeThing]
    public var spare: [HomeThing]
    public var capacity: [HomeItemKind: Int]
}

public struct WineOffer: Identifiable, Equatable, Sendable {
    public var wine: WineKind
    public var price: Double
    public var id: String { wine.id }
}

public extension GameEngine {
    func stylePrice(_ style: HomeStyle) -> Double { style.basePrice == 0 ? 0 : homeCurrency.scaledPrice(style.basePrice) }

    func winePrice(_ wine: WineKind) -> Double { homeCurrency.scaledPrice(wine.basePrice) }

    func wineOffers() -> [WineOffer] { HomeCatalog.wines.map { WineOffer(wine: $0, price: winePrice($0)) } }

    private func ownedThings() -> [HomeThing] {
        var out: [HomeThing] = []
        for p in luxuryPieces where p.companyID == 0 && !(p.use == "museum" && p.until > state.week) {
            let kind: HomeItemKind?
            switch p.item.category {
            case "art": kind = .art
            case "watches": kind = .watches
            case "yachts": kind = .yacht
            default: kind = nil
            }
            guard let kind else { continue }
            out.append(HomeThing(id: HomeKey.luxury(p.id), kind: kind, title: p.item.name, value: p.value, paid: p.paid, artItemID: p.item.id,
                                 ageYears: Double(state.week - p.week) / 52, homeID: nil, room: nil))
        }
        for x in state.luxuryRecords {
            guard let wine = HomeCatalog.wine(x["k"].string) else { continue }
            out.append(HomeThing(id: HomeKey.luxury(x["id"].int), kind: .wine, title: wine.name, value: x["val"].double, paid: x["price"].double, artItemID: wine.id,
                                 ageYears: Double(state.week - x["w"].int) / 52, homeID: nil, room: nil))
        }
        for i in PlayerInventory.items(state) where i.kind == "luxury" && i.isFree {
            let category = Luxury.item(i.ref)?.category
            let kind: HomeItemKind = category == "art" ? .art : category == "watches" ? .watches : .object
            out.append(HomeThing(id: "i" + i.id, kind: kind, title: i.title, value: i.value, paid: i.paid, artItemID: i.ref, ageYears: Double(i.age), homeID: nil, room: nil))
        }
        return out
    }

    func homeThings() -> [HomeThing] {
        let record = state.homesRecord
        var place: [String: (String, HomeRoomID)] = [:]
        for home in homes() where !home.isLet {
            guard let setup = record.homes[home.id] else { continue }
            for room in home.rooms {
                for id in setup.rooms[room.rawValue]?.items ?? [] where place[id] == nil { place[id] = (home.id, room) }
            }
        }
        return ownedThings().map { thing in
            var out = thing
            if let at = place[thing.id] { out.homeID = at.0; out.room = at.1 }
            return out
        }
    }

    func homeRoom(_ key: String, _ room: HomeRoomID) -> HomeRoomRead? {
        guard let home = home(key), home.rooms.contains(room) else { return nil }
        let setup = state.homesRecord.homes[key]?.rooms[room.rawValue] ?? HomeRoomSetup()
        var chosen: [HomeStyleSlot: String] = [:]
        var choices: [HomeStyleSlot: [HomeStyleChoice]] = [:]
        for slot in HomeCatalog.slots(for: room) {
            let pick = setup.styles[slot.rawValue] ?? HomeCatalog.styles(slot)[0].id
            chosen[slot] = pick
            choices[slot] = HomeCatalog.styles(slot).map { style in
                let owned = style.basePrice == 0 || setup.owned.contains(slot.rawValue + "." + style.id)
                return HomeStyleChoice(style: style, price: owned ? 0 : stylePrice(style), owned: owned, selected: style.id == pick)
            }
        }
        let things = homeThings()
        var capacity: [HomeItemKind: Int] = [:]
        for kind in [HomeItemKind.art, .watches, .wine, .yacht, .object] {
            let n = HomeCatalog.capacity(room, kind: kind)
            if n > 0 { capacity[kind] = n }
        }
        return HomeRoomRead(room: room, chosen: chosen, choices: choices, things: things.filter { $0.homeID == key && $0.room == room },
                            spare: things.filter { $0.homeID == nil && capacity[$0.kind] != nil }, capacity: capacity)
    }

    @discardableResult
    mutating func chooseHomeStyle(_ key: String, room: HomeRoomID, slot: HomeStyleSlot, style id: String) -> Result<Void, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        guard home.rooms.contains(room) else { return .failure(.noRoom) }
        guard !home.isLet else { return .failure(.isLet) }
        guard HomeCatalog.slots(for: room).contains(slot), let style = HomeCatalog.style(slot, id) else { return .failure(.notPossible) }
        let tag = slot.rawValue + "." + style.id
        let owned = style.basePrice == 0 || (state.homesRecord.homes[key]?.rooms[room.rawValue]?.owned.contains(tag) ?? false)
        let price = owned ? 0 : stylePrice(style)
        guard state.cash >= price else { return .failure(.notEnoughCash) }
        update { s, _, _ in
            if price > 0 {
                Payments.playerPays(&s, price, label: "Home: \(style.title) for the \(room.title.lowercased())")
                s.books.add("oth", price)
            }
            var record = s.homesRecord
            var setup = record.homes[key] ?? HomeSetup()
            var r = setup.rooms[room.rawValue] ?? HomeRoomSetup()
            r.styles[slot.rawValue] = style.id
            if style.basePrice > 0, !r.owned.contains(tag) { r.owned.append(tag) }
            setup.rooms[room.rawValue] = r
            record.homes[key] = setup
            s.homesRecord = record
        }
        return .success(())
    }

    @discardableResult
    mutating func placeHomeThing(_ thingID: String, home key: String, room: HomeRoomID) -> Result<Void, HomeRefusal> {
        guard let read = homeRoom(key, room), let home = home(key) else { return .failure(.noRoom) }
        guard !home.isLet else { return .failure(.isLet) }
        guard let thing = homeThings().first(where: { $0.id == thingID }) else { return .failure(.notOwned) }
        if let until = lentUntil(thingID) { return .failure(.refused("It is lent to a friend's museum until \(until).")) }
        let held = read.things.filter { $0.kind == thing.kind && $0.id != thingID }.count
        guard held < (read.capacity[thing.kind] ?? 0) else { return .failure(.noSpace) }
        update { s, _, _ in
            var record = s.homesRecord
            Self.take(thingID, out: &record)
            var setup = record.homes[key] ?? HomeSetup()
            var r = setup.rooms[room.rawValue] ?? HomeRoomSetup()
            r.items.append(thingID)
            setup.rooms[room.rawValue] = r
            record.homes[key] = setup
            s.homesRecord = record
        }
        refreshHomeCollections()
        return .success(())
    }

    @discardableResult
    mutating func removeHomeThing(_ thingID: String) -> Result<Void, HomeRefusal> {
        guard homeThings().contains(where: { $0.id == thingID && $0.homeID != nil }) else { return .failure(.notPossible) }
        update { s, _, _ in
            var record = s.homesRecord
            Self.take(thingID, out: &record)
            s.homesRecord = record
        }
        return .success(())
    }

    private static func take(_ thingID: String, out record: inout HomesRecord) {
        for (key, var setup) in record.homes {
            for (room, var r) in setup.rooms {
                r.items.removeAll { $0 == thingID }
                setup.rooms[room] = r
            }
            record.homes[key] = setup
        }
    }

    @discardableResult
    mutating func buyWine(_ wineID: String) -> Result<String, HomeRefusal> {
        guard let wine = HomeCatalog.wine(wineID) else { return .failure(.notPossible) }
        let price = winePrice(wine)
        guard state.cash >= price else { return .failure(.notEnoughCash) }
        var id = 0
        update { s, _, _ in
            Payments.playerPays(&s, price, label: "Wine: \(wine.name)")
            id = s.makeID()
            s.luxuryRecords = s.luxuryRecords + [.object(["id": .number(Double(id)), "k": .string(wine.id), "price": .number(price), "val": .number(price), "w": .number(Double(s.week))])]
        }
        return .success(HomeKey.luxury(id))
    }

    @discardableResult
    mutating func sellWine(_ thingID: String) -> Result<Double, HomeRefusal> {
        guard !museumShows(thingID) else { return .failure(.refused("It is on show in your museum. Take it down first.")) }
        if let until = lentUntil(thingID) { return .failure(.refused("It is lent to a friend's museum until \(until).")) }
        guard let id = HomeKey.luxuryID(thingID), let x = state.luxuryRecords.first(where: { $0["id"].int == id }), let wine = HomeCatalog.wine(x["k"].string) else { return .failure(.notOwned) }
        let got = jsRound(x["val"].double * (1 - Luxury.sellFee))
        update { s, _, _ in
            s.luxuryRecords = s.luxuryRecords.filter { $0["id"].int != id }
            Payments.playerReceives(&s, got, label: "Sold wine: \(wine.name)")
            if got > x["price"].double { s.tax.gains += got - x["price"].double }
            var record = s.homesRecord
            Self.take(thingID, out: &record)
            s.homesRecord = record
        }
        return .success(got)
    }

    func homeCollections() -> [HomeCollectionRead] {
        let things = homeThings().filter { $0.homeID != nil }
        let earned = Set(state.homesRecord.plaques)
        let count: [HomeCollectionID: Int] = [
            .cellar: Set(things.filter { $0.kind == .wine }.map(\.artItemID)).count,
            .gallery: Set(things.filter { $0.kind == .art }.map(\.artItemID)).count,
            .watches: Set(things.filter { $0.kind == .watches }.map(\.artItemID)).count,
            .garage: cars().filter { $0.homeID != nil }.count,
            .abroad: Set(homes().filter { !$0.isLuxury && !$0.isRented }.map(\.countryCode)).count,
        ]
        return HomeCollectionID.allCases.map { id in
            HomeCollectionRead(id: id, have: min(id.target, count[id] ?? 0), target: id.target, earned: earned.contains(id.rawValue))
        }
    }

    mutating func refreshHomeCollections() {
        let new = homeCollections().filter { !$0.earned && $0.have >= $0.target }
        guard !new.isEmpty else { return }
        update { s, _, _ in
            var record = s.homesRecord
            record.plaques += new.map(\.id.rawValue)
            s.homesRecord = record
            for c in new { s.addMessage(kind: "info", from: "Homes", title: "A plaque: \(c.id.title)", body: "The collection is complete.", tone: "good") }
        }
    }
}

public extension GameEngine {
    func homeFrameArt(_ key: String, room: HomeRoomID) -> [String] {
        let count = [HomeRoomID.living, .bedroom, .office].contains(room) ? 1 : room == .gallery ? 4 : 0
        return displayed(.art, home: key, room: room, limit: count)
    }

    func homeShelfWines(_ key: String) -> [String] { displayed(.wine, home: key, room: .cellar, limit: 5) }

    private func displayed(_ kind: HomeItemKind, home key: String, room: HomeRoomID, limit: Int) -> [String] {
        guard limit > 0 else { return [] }
        let owned = homeThings().filter { $0.kind == kind }
        let here = owned.filter { $0.homeID == key && $0.room == room }
        return (here + owned.filter { $0.homeID == nil }).prefix(limit).map(\.artItemID)
    }
}
