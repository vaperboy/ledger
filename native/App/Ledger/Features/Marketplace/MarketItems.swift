import Foundation
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

enum MarketCategory: String, CaseIterable, Hashable, Sendable {
    case materials = "Materials", machines = "Machines", vehicles = "Vehicles", places = "Places", businesses = "Businesses", luxury = "Luxury", homes = "Homes", looks = "Looks"
}

enum MarketSort: String, CaseIterable, Hashable {
    case newest = "Newest", low = "Price low to high", high = "Price high to low"
}

enum MarketItemSource: Hashable, Sendable {
    case engine(Int)
    case player(String)
}

struct MarketItem: Equatable, Identifiable, Sendable {
    var id: String
    var source: MarketItemSource
    var category: MarketCategory
    var kind: String
    var title: String
    var seller: String
    var amount: Double
    var stock: Int
    var inStock: Bool
    var chip: String
    var mine: Bool
    var online: Bool?
    var daysListed: Int
    var daysLeft: Int
    var photo: ArtSource?
    var groupIDs: [Int]
    var listingKind: ListingKind?
    var family = ""
    var tradeID = ""
    var usual = 0.0
    var place: PlacePictureKey? = nil
    var realDaysLeft: Int? = nil
    var onServer = false

    var subline: String {
        var parts: [String] = [mine ? "You" : seller]
        if !chip.isEmpty { parts.append(chip.prefix(1).lowercased() + chip.dropFirst()) }
        if online == true && !mine { parts.append("online") }
        return parts.joined(separator: ", ")
    }

    var off: Int {
        if mine || listingKind == .businessShare { return 0 }
        let below: Int = MarketBrowse.percentBelow(price: amount, usual: usual)
        return below >= 5 ? below : 0
    }

    var tag: String? {
        if mine { return "Your listing" }
        if listingKind == .businessShare { return "Share" }
        let below: Int = off
        return below > 0 ? Figures.percentPoints(Double(below), decimals: 0) + " below usual" : nil
    }

    var search: MarketSearchEntry { MarketSearchEntry(name: title, seller: seller, category: category.rawValue, kind: kind) }

    var rowID: Int? {
        if case .engine(let id) = source { return id }
        return nil
    }

    var playerListingID: String? {
        if case .player(let id) = source { return id }
        return nil
    }
}

enum MarketBrowse {
    static let engineKinds: [ListingKind] = [.equipmentOrVehicle, .buildingForSale, .plot, .wholeBusiness, .businessShare].filter { MarketplaceBridge.isListedInMarketplace($0) }

    static func engineItems(_ e: GameEngine, countryCode: String) -> [MarketItem] {
        engineKinds.flatMap { (kind: ListingKind) -> [MarketItem] in
            e.marketListings(kind: kind, countryCode: countryCode).map { (row: MarketListingRow) -> MarketItem in item(row, e) }
        }
    }

    static func category(_ row: MarketListingRow) -> MarketCategory {
        switch row.kind {
        case .equipmentOrVehicle: return row.assets.first?.kind == .vehicle ? .vehicles : .machines
        case .buildingForSale, .buildingForRent, .plot, .plotForRent: return .places
        case .goods: return .materials
        case .wholeBusiness, .businessShare: return .businesses
        }
    }

    static func kindWord(_ row: MarketListingRow) -> String {
        switch row.kind {
        case .equipmentOrVehicle: return row.assets.first?.kind == .vehicle ? "vehicle" : "equipment"
        case .buildingForSale, .buildingForRent: return "building"
        case .plot, .plotForRent: return "plot"
        case .wholeBusiness: return "business"
        case .businessShare: return "share"
        case .goods: return "goods"
        }
    }

    static func chip(_ row: MarketListingRow) -> String {
        if row.isShopStock { return TradeWords.age(0) }
        switch row.kind {
        case .equipmentOrVehicle: return row.quantity > 1 ? "\(row.quantity) available" : TradeWords.age(row.ageYears)
        case .buildingForSale, .buildingForRent: return "Building"
        case .plot, .plotForRent: return "Plot"
        case .wholeBusiness: return "Whole business"
        case .businessShare: return TradeWords.share(row.sharePercent ?? 0) + " share"
        case .goods: return TradeWords.quantity(row.quantity, unit: row.unitName)
        }
    }

    static func percentBelow(price: Double, usual: Double) -> Int {
        usual > 0 && price < usual ? Int(((1 - price / usual) * 100).rounded()) : 0
    }

    static func deals(_ items: [MarketItem], limit: Int) -> [MarketItem] {
        Array(items.filter { (i: MarketItem) -> Bool in i.off > 0 }.sorted { (a: MarketItem, b: MarketItem) -> Bool in a.off != b.off ? a.off > b.off : a.title < b.title }.prefix(limit))
    }

    static func standing(price: Double, usual: Double) -> String {
        guard usual > 0 else { return "Seller's price" }
        if price > usual * 1.1 { return "High" }
        if price < usual * 0.9 { return "Low" }
        return "Fair"
    }

    static func item(_ row: MarketListingRow, _ e: GameEngine) -> MarketItem {
        let parsed = MarketListing(row)
        return MarketItem(id: "e\(row.id)", source: .engine(row.id), category: category(row), kind: kindWord(row), title: row.title, seller: row.sellerName,
                          amount: row.unitPrice, stock: row.kind == .equipmentOrVehicle ? row.buyableCount : 1,
                          inStock: row.isShopStock, chip: chip(row), mine: row.isMine, online: nil, daysListed: max(0, MarketCalendar.listingDurationDays - row.daysLeft),
                          daysLeft: row.daysLeft, photo: buildingPhoto(row, e) ?? TradePicture.source(row), groupIDs: row.groupIDs.isEmpty ? [row.id] : row.groupIDs, listingKind: row.kind,
                          family: parsed.family, tradeID: parsed.tradeID, usual: row.referencePrice, place: placeKey(row), realDaysLeft: row.realDaysLeft,
                          onServer: e.serverListingID(forLocal: row.id) != nil || e.serverBusinessListing(localID: row.id) != nil)
    }

    static func placeKey(_ row: MarketListingRow) -> PlacePictureKey? {
        switch row.kind {
        case .buildingForSale, .buildingForRent, .plot, .plotForRent: return row.assets.first.map { PlacePictureKey.asset($0) }
        default: return nil
        }
    }

    static func buildingPhoto(_ row: MarketListingRow, _ e: GameEngine) -> ArtSource? {
        guard row.kind == .buildingForSale || row.kind == .buildingForRent, let ref = row.assets.first, e.home(listed: row.assets) != nil else { return nil }
        return MarketPictures.building(ref, title: row.title, e)
    }

    static func playerCategory(_ kind: String) -> MarketCategory {
        switch kind {
        case "equipment": return .machines
        case "luxury": return .luxury
        default: return .vehicles
        }
    }

    static func playerItems(_ listings: [PlayerListing], _ e: GameEngine, now: Double) -> [MarketItem] {
        listings.filter { (l: PlayerListing) -> Bool in l.status == "active" }.map { (l: PlayerListing) -> MarketItem in
            MarketItem(id: "p" + l.id, source: .player(l.id), category: playerCategory(l.kind), kind: l.kind, title: l.title, seller: l.mine ? "You" : l.sellerName,
                       amount: e.internalAmount(l.price, currency: l.currency), stock: 1,
                       inStock: false, chip: ListingFormat.condition(of: l), mine: l.mine, online: l.sellerOnline, daysListed: max(0, Int((now - l.postedAt) / 86_400)),
                       daysLeft: 0, photo: MarketPhoto.player(kind: l.kind, family: l.family, ref: l.item["ref"].string, seed: l.itemID, title: l.title), groupIDs: [], listingKind: nil)
        }
    }

    static func visible(_ items: [MarketItem], category: MarketCategory?, query: String, recentOnly: Bool, onlineOnly: Bool, sort: MarketSort) -> [MarketItem] {
        var kept: [MarketItem] = MarketSearch.filter(items, query: query, category: category?.rawValue) { (i: MarketItem) -> MarketSearchEntry in i.search }
        if recentOnly { kept = kept.filter { (i: MarketItem) -> Bool in i.daysListed <= 3 } }
        if onlineOnly { kept = kept.filter { (i: MarketItem) -> Bool in i.online != false } }
        return kept.sorted { (a: MarketItem, b: MarketItem) -> Bool in
            switch sort {
            case .newest: return a.daysListed != b.daysListed ? a.daysListed < b.daysListed : a.title < b.title
            case .low: return a.amount != b.amount ? a.amount < b.amount : a.title < b.title
            case .high: return a.amount != b.amount ? a.amount > b.amount : a.title < b.title
            }
        }
    }
}

extension MarketWords {
    static func noun(_ category: MarketCategory?, _ count: Int) -> String {
        switch category {
        case nil: return count == 1 ? "thing" : "things"
        case .materials: return count == 1 ? "material" : "materials"
        case .machines: return count == 1 ? "machine" : "machines"
        case .vehicles: return count == 1 ? "vehicle" : "vehicles"
        case .places: return count == 1 ? "place" : "places"
        case .businesses: return count == 1 ? "business" : "businesses"
        case .luxury: return count == 1 ? "luxury thing" : "luxury things"
        case .homes: return count == 1 ? "home" : "homes"
        case .looks: return count == 1 ? "look" : "looks"
        }
    }

    static func order(_ sort: MarketSort) -> String {
        switch sort {
        case .newest: return "newest first"
        case .low: return "cheapest first"
        case .high: return "dearest first"
        }
    }

    static func found(_ count: Int, category: MarketCategory?, sort: MarketSort) -> String {
        "\(count.whole) \(noun(category, count)), \(order(sort))"
    }

    static func nothing(category: MarketCategory?, recentOnly: Bool, onlineOnly: Bool, query: String) -> String {
        let text: String = query.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { return "Nothing matches \u{201C}" + text + "\u{201D}. Try another word." }
        let things: String = noun(category, 0)
        if recentOnly && onlineOnly { return "No \(things) from online sellers were posted in the last 3 days." }
        if recentOnly { return "No \(things) were posted in the last 3 days." }
        if onlineOnly { return "No \(things) from a seller who is online." }
        return "No \(things) are for sale here now."
    }
}

struct MarketEngineSummary: ScreenSummary {
    var items: [MarketItem] = []
    var countryName = ""

    static func make(_ e: GameEngine, countryCode: String) -> MarketEngineSummary {
        MarketEngineSummary(items: MarketBrowse.engineItems(e, countryCode: countryCode), countryName: e.marketCountryName(countryCode))
    }
}
