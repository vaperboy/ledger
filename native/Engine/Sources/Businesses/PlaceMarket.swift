import Foundation
import GameCore
import Countries
import Finance

public enum PlaceMarket {
    public enum Category: String, CaseIterable, Sendable {
        case offices, shops, retail
        public var title: String {
            switch self {
            case .offices: return "Offices"
            case .shops: return "Shops"
            case .retail: return "Retail and storage"
            }
        }
    }

    public static func priceWord(perMetre: Double, among others: [Double]) -> String? {
        let sorted: [Double] = others.filter { $0 > 0 }.sorted()
        guard perMetre > 0, sorted.count >= 3 else { return nil }
        let middle: Double = sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        if perMetre < middle * 0.9 { return "low price" }
        if perMetre > middle * 1.1 { return "high price" }
        return "normal price"
    }

    public struct Offer: Identifiable, Equatable {
        public var id: String
        public var originCompanyID: Int
        public var listing: CompanySetup.Listing
        public var placeKind: String
        public var category: Category
        public var buildingType: String
        public var cityID: String
        public var cityName: String
        public var canBuy: Bool
        public var title: String = ""
        public var photoSlot: Int = 0
        public var listingID: Int = 0
        public var price: Double = 0
        public var isSale: Bool = false
        public var contractAvailable: Bool = false
        public var cityPlaceID: String = ""
        public var countryCode: String = ""
        public var fromCity: Bool { !cityPlaceID.isEmpty }

        public init(id: String, originCompanyID: Int, listing: CompanySetup.Listing, placeKind: String, category: Category, buildingType: String, cityID: String, cityName: String,
                    canBuy: Bool, title: String, photoSlot: Int, listingID: Int, price: Double, isSale: Bool, contractAvailable: Bool = false) {
            self.id = id; self.originCompanyID = originCompanyID; self.listing = listing; self.placeKind = placeKind; self.category = category
            self.buildingType = buildingType; self.cityID = cityID; self.cityName = cityName; self.canBuy = canBuy; self.title = title
            self.photoSlot = photoSlot; self.listingID = listingID; self.price = price; self.isSale = isSale
            self.contractAvailable = contractAvailable
        }
    }

    public struct Candidate: Identifiable, Equatable {
        public var id: Int { companyID }
        public var companyID: Int
        public var name: String
        public var cash: Double
        public var monthlyRent: Double
        public var upfrontRent: Double
        public var upfrontBuy: Double
        public var canRent: Bool
        public var canBuy: Bool
        public var hasPlace: Bool

        public init(companyID: Int, name: String, cash: Double, monthlyRent: Double, upfrontRent: Double, upfrontBuy: Double, canRent: Bool, canBuy: Bool, hasPlace: Bool) {
            self.companyID = companyID; self.name = name; self.cash = cash; self.monthlyRent = monthlyRent; self.upfrontRent = upfrontRent
            self.upfrontBuy = upfrontBuy; self.canRent = canRent; self.canBuy = canBuy; self.hasPlace = hasPlace
        }
    }

    public struct Rented: Identifiable, Equatable {
        public var id: Int { companyID }
        public var companyID: Int
        public var companyName: String
        public var placeName: String
        public var landlord: String
        public var squareMetres: Double
        public var buildingType: String
        public var cityName: String
        public var category: Category
        public var owned: Bool
        public var monthlyRent: Double
        public var deposit: Double
        public var atHome: Bool
        public var isHomeTrade: Bool
        public var title: String = ""
        public var photoSlot: Int = 0
    }

    public static func placeKind(_ co: Company, _ bd: Trade) -> String? {
        guard bd.family != "rent", let k = bd.premisesKind, k != "none" else { return nil }
        return k == "home" ? PremisesExtras.placeKind(bd) : k
    }

    public static func category(kind: String, squareMetres: Double) -> Category {
        switch kind {
        case "office", "clinic": return .offices
        case "shop", "kitchen", "hotel", "gym": return squareMetres >= 400 ? .retail : .shops
        default: return .retail
        }
    }

    public static func eligible(_ s: GameState, data: GameData) -> [Company] {
        s.companies.filter { co in
            guard co.status.isLive, let bd = data.catalog[co.type] else { return false }
            return placeKind(co, bd) != nil
        }
    }

    public static func rented(_ s: GameState, data: GameData) -> [Rented] {
        var out: [Rented] = []
        for co in eligible(s, data: data) {
            guard let bd = data.catalog[co.type], let kind = placeKind(co, bd) else { continue }
            let prem = s.premises(of: co)
            if !prem.hasPlace && !PremisesExtras.isHomeTrade(bd) { continue }
            let cityName = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? co.cityID
            let home = PremisesExtras.isAtHome(s, co, bd)
            let placeKindNow = prem.kind ?? kind
            let typeName = data.catalog.tables.premises[placeKindNow]?.name ?? "Premises"
            let shownName: String = !prem.title.isEmpty ? prem.title : (prem.tierName.isEmpty ? typeName : prem.tierName)
            let slot: Int = prem.photoSlot ?? PlaceNames.photoSlot(seed: s.seed, group: "rented:" + String(co.id), index: 0)
            let landlord = prem.landlord.map { ComputerLandlords.shownName($0, role: .land, countries: data.countries) } ?? ""
            out.append(Rented(companyID: co.id, companyName: co.name, placeName: shownName, landlord: landlord,
                              squareMetres: prem.squareMetres, buildingType: typeName, cityName: cityName, category: category(kind: placeKindNow, squareMetres: prem.squareMetres),
                              owned: prem.owned && prem.hasPlace, monthlyRent: prem.owned ? 0 : prem.monthlyRent, deposit: prem.deposit,
                              atHome: home, isHomeTrade: PremisesExtras.isHomeTrade(bd), title: shownName, photoSlot: slot))
        }
        return out
    }

    public static func targets(_ s: GameState, from companyID: Int, data: GameData) -> [Candidate] {
        guard let from = s.company(companyID), let fbd = data.catalog[from.type], let kind = placeKind(from, fbd) else { return [] }
        let prem = s.premises(of: from)
        guard prem.isRented else { return [] }
        var out: [Candidate] = []
        for co in eligible(s, data: data) where co.id != companyID && co.cityID == from.cityID {
            guard let bd = data.catalog[co.type], placeKind(co, bd) == kind else { continue }
            let own = s.premises(of: co)
            if own.owned && own.hasPlace { continue }
            let back = own.isRented ? own.deposit : 0
            out.append(Candidate(companyID: co.id, name: co.name, cash: s.cash, monthlyRent: prem.monthlyRent, upfrontRent: 0, upfrontBuy: 0,
                                 canRent: s.cash + back >= 0, canBuy: false, hasPlace: own.hasPlace))
        }
        return out
    }

    public enum MoveResult: Equatable { case ok, notRented, notPossible, notEnoughCash }

    public static func reassign(_ s: inout GameState, from: Int, to: Int, data: GameData) -> MoveResult {
        guard from != to, let fi = s.companyIndex(from), let ti = s.companyIndex(to),
              let fbd = data.catalog[s.companies[fi].type], let tbd = data.catalog[s.companies[ti].type],
              let fk = placeKind(s.companies[fi], fbd), let tk = placeKind(s.companies[ti], tbd), s.companies[ti].status.isLive else { return .notPossible }
        let prem = s.premises(ofBusiness: from)
        guard prem.isRented, let building = prem.building else { return .notRented }
        guard fk == tk, s.companies[fi].cityID == s.companies[ti].cityID else { return .notPossible }
        let toPrem = s.premises(ofBusiness: to)
        if toPrem.owned && toPrem.hasPlace { return .notPossible }
        CompanySetup.returnDeposit(&s, companyID: to)
        s.releasePremises(ofBusiness: to)
        CompanySetup.returnDeposit(&s, companyID: from)
        s.useBuilding(building, forBusiness: to)
        if prem.deposit > 0 { Payments.companyPays(&s, companyID: to, amount: prem.deposit, category: nil, label: "Lease deposit (3 months)") }
        var fromEq = s.equipmentRecords(of: from)
        if !fromEq["fit"].isNull {
            var toEq = s.equipmentRecords(of: to)
            toEq["fit"] = fromEq["fit"]
            s.setEquipmentRecords(toEq, for: to)
            fromEq = .object(fromEq.object.filter { $0.key != "fit" })
            s.setEquipmentRecords(fromEq, for: from)
        }
        let place = !prem.title.isEmpty ? prem.title : (prem.tierName.isEmpty ? "the place" : prem.tierName)
        s.note("\(s.companies[ti].name) took over the lease of \(place) from \(s.companies[fi].name).", tone: "n", companyID: to)
        return .ok
    }
}

extension PlaceMarket {
    public struct Shelf: Sendable {
        public var kinds: [String]
        public var sizes: [(kind: String, squareMetres: Double)]
    }

    public static let shelves: [Shelf] = [
        Shelf(kinds: ["shop", "gym"], sizes: [("shop", 60), ("shop", 160)]),
        Shelf(kinds: ["office", "clinic"], sizes: [("office", 40), ("office", 120)]),
        Shelf(kinds: ["kitchen"], sizes: [("kitchen", 90), ("kitchen", 180)]),
        Shelf(kinds: ["warehouse", "industrial", "yard"], sizes: [("warehouse", 200), ("industrial", 300)]),
        Shelf(kinds: ["hotel"], sizes: [("hotel", 800)])
    ]
    public static let shelfTiers: Set<Int> = [1, 2, 3]
    public static let shelfLimit = 8

    public struct RentOutcome: Equatable {
        public var result: CompanySetup.PremisesResult
        public var reference: String
        public init(result: CompanySetup.PremisesResult, reference: String) { self.result = result; self.reference = reference }
    }
}
