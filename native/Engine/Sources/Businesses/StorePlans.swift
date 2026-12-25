import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum StorePlans {
    public struct Choices: Hashable, Sendable {
        public var pace: Stores.FitOutPace
        public var buyMachines: Bool
        public var hireTeam: Bool
        public var bring: Int?
        public init(pace: Stores.FitOutPace = .standard, buyMachines: Bool = true, hireTeam: Bool = true, bring: Int? = nil) {
            self.pace = pace
            self.buyMachines = buyMachines
            self.hireTeam = hireTeam
            self.bring = bring
        }
    }

    public struct Need: Equatable, Sendable {
        public var turnedAwayPerDay: Double
        public var cash: Double
        public var manager: String?
        public var suppliesShare: Double
        public var bigger: CompanySetup.Listing?
        public var biggerExtraPerDay: Double
        public var biggerCost: Double
        public var biggerWeeks: Int
        public var openCost: Double?
        public func canPay(growingThisOne: Bool) -> Bool {
            growingThisOne ? cash >= biggerCost : (openCost.map { cash >= $0 } ?? (cash > 0))
        }
    }

    public struct Site: Equatable, Sendable, Identifiable {
        public var id: String { cityID + "|" + String(listing.index) }
        public var cityID: String
        public var cityName: String
        public var listing: CompanySetup.Listing
        public var terms: CompanySetup.PremisesTerms
        public var areaRentPerM2: Double
        public var customersPerDay: Double
        public var sharedShare: Double
    }

    public struct Role: Equatable, Sendable {
        public var role: String
        public var name: String
        public var count: Int
        public var monthlyWage: Double
    }

    public struct Machine: Equatable, Sendable {
        public var id: String
        public var name: String
        public var count: Int
        public var cost: Double
    }

    public struct Preparation: Equatable, Sendable {
        public var fitOutWeeks: Int
        public var weeksToBeKnown: Int
        public var fitOutCost: Double
        public var deposit: Double
        public var machines: [Machine]
        public var team: [Role]
        public var machineCost: Double { machines.reduce(0) { $0 + $1.cost } }
        public var people: Int { team.reduce(0) { $0 + $1.count } }
        public var monthlyWages: Double { team.reduce(0) { $0 + $1.monthlyWage * Double($1.count) } }
        public var monthlyOverhead: Double
        public var marginPerSale: Double
        public func salesADayToBreakEven(monthlyRent: Double) -> Double? {
            marginPerSale > 0 ? (monthlyRent + monthlyWages + monthlyOverhead) / marginPerSale / (365.0 / 12) : nil
        }
        public func needsMoreSalesThanThePlaceGets(monthlyRent: Double, salesADay: Double) -> Bool {
            salesADayToBreakEven(monthlyRent: monthlyRent).map { $0 > salesADay } ?? true
        }
    }

    static let weeksPerMonth = 52.0 / 12

    private static func context(_ s: GameState, _ companyID: Int, _ data: GameData) -> (co: Company, bd: Trade, w: World)? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
        return (co, bd, World(state: s, data: data))
    }

    public static func need(_ s: GameState, companyID: Int, data: GameData) -> Need? {
        guard let (co, bd, w) = context(s, companyID, data) else { return nil }
        let turned = max(0, co.lastWeek.demand - co.lastWeek.units) / 7
        let now = s.premises(of: co)
        let capacity = CapacityModel.compute(co, bd, w).capacity
        let bigger = Stores.isMoving(s, businessID: companyID) || now.owned ? nil
            : CompanySetup.listings(for: co, bd, w).filter { $0.squareMetres > now.squareMetres * 1.1 }.min { $0.squareMetres < $1.squareMetres }
        var extra = 0.0
        var cost = 0.0
        var weeks = 0
        if let bigger, let terms = CompanySetup.premisesTerms(co, bigger, data: data, world: w) {
            var trial = s
            trial.setPremisesSquareMetres(bigger.squareMetres, ofBusiness: companyID)
            extra = max(0, CapacityModel.compute(co, bd, World(state: trial, data: data)).capacity - capacity) / 7
            cost = terms.deposit + terms.fitOut
            weeks = Stores.fitOutWeeks(kind: now.kind ?? bd.premisesKind ?? "", squareMetres: bigger.squareMetres)
        }
        return Need(turnedAwayPerDay: turned, cash: s.cash, manager: co.managerID.flatMap { s.people[$0]?.name },
                    suppliesShare: GoodsFlow.availability(s, co, bd, w), bigger: bigger, biggerExtraPerDay: extra, biggerCost: cost, biggerWeeks: weeks,
                    openCost: openingCost(s, companyID: companyID, data: data))
    }

    private static func record(_ s: GameState, _ co: Company, _ bd: Trade, cityID: String, listing: CompanySetup.Listing, data: GameData) -> HoldingRecord? {
        var probe = co
        probe.cityID = cityID
        return s.holdings.record(listing.building) ?? CompanySetup.offeredBuildings(for: probe, bd, World(state: s, data: data)).first { $0.ref == listing.building }
    }

    private static func ownVolume(_ co: Company, _ bd: Trade, _ w: World) -> (demand: Double, proven: Double) {
        let demand = DemandModel.compute(co, bd, w)
        let home = Stores.demandFactors(co, bd, w).home
        let alone = demand.customers / max(1, home + Stores.demandFactors(co, bd, w).stores.reduce(0, +))
        return (alone, min(alone * home, CapacityModel.compute(co, bd, w).capacity * Stores.crowdWorthFollowing) / max(1, home))
    }

    public static func sites(_ s: GameState, companyID: Int, data: GameData) -> [Site] {
        guard let (co, bd, w) = context(s, companyID, data) else { return [] }
        let volume = ownVolume(co, bd, w).proven
        return (data.countries[co.countryCode]?.cities ?? []).flatMap { city -> [Site] in
            let listings = CompanySetup.locationListings(for: co, cityID: city.id, bd, w)
            var probe = co
            probe.cityID = city.id
            let priced = listings.compactMap { l in CompanySetup.premisesTerms(probe, l, data: data, world: w).map { (l, $0) } }
            let area = priced.isEmpty ? 0 : priced.reduce(0) { $0 + $1.1.rentPerM2Year } / Double(priced.count)
            return priced.compactMap { listing, terms in
                guard let record = record(s, co, bd, cityID: city.id, listing: listing, data: data) else { return nil }
                let outlook = Stores.prospect(record, co, bd, w)
                return Site(cityID: city.id, cityName: city.name, listing: listing, terms: terms, areaRentPerM2: area,
                            customersPerDay: volume * outlook.share / 7, sharedShare: outlook.shared)
            }
        }
    }

    public static func preparation(_ s: GameState, companyID: Int, site: Site, pace: Stores.FitOutPace, data: GameData) -> Preparation? {
        guard let (co, bd, w) = context(s, companyID, data) else { return nil }
        let size = Stores.size(squareMetres: site.listing.squareMetres, bd)
        let kind = PremisesExtras.isHomeTrade(bd) ? PremisesExtras.placeKind(bd) : (bd.premisesKind ?? "")
        let overhead = bd.fixedWeekly * pow(size, 0.6) * CompanyCosts.overheadIndex(w.countries.city(site.cityID, preferring: co.countryCode)?.city) * w.inflationIndex
        let price = Pricing.ticket(co, bd, w)
        let margin = price * max(0, 1 - CompanyWeek.costRate(co, bd, w, state: s) * LocalGoods.costFactor(co, bd) / Pricing.markup(co, bd, w))
        return Preparation(fitOutWeeks: Stores.fitOutWeeks(kind: kind, squareMetres: site.listing.squareMetres, pace: pace), weeksToBeKnown: Int(Stores.weeksToBeKnown),
                           fitOutCost: site.terms.fitOut * pace.costFactor, deposit: site.terms.deposit, machines: machines(co, bd, w, size: size),
                           team: team(s, co, bd, w, size: size, data: data), monthlyOverhead: overhead * weeksPerMonth, marginPerSale: margin)
    }

    private static func machines(_ co: Company, _ bd: Trade, _ w: World, size: Double) -> [Machine] {
        Stores.countedEquipment(bd).compactMap { e in
            let n = Stores.equipmentNeed(e, size: size)
            return n > 0 ? Machine(id: e.id, name: e.name, count: n, cost: CompanySetup.equipmentPrice(e, company: co, w) * Double(n)) : nil
        }
    }

    private static func team(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World, size: Double, data: GameData) -> [Role] {
        if bd.hasTrait("noStaff") { return [] }
        let factor = w.country(co).employerCostFactor
        return Stores.staffNeed(bd, size: size).filter { $0.count > 0 }.map { need in
            Role(role: need.role, name: data.catalog.tables.roles[need.role]?.name ?? need.role, count: need.count,
                 monthlyWage: Wages.market(role: need.role, company: co, state: s, data: data) * factor)
        }
    }

    static let costProbeCash = 1_000_000_000_000.0

    public static func signingCost(_ s: GameState, companyID: Int, site: Site, choices: Choices, data: GameData) -> Double? {
        var trial = s
        Ledger.move(&trial, costProbeCash, why: "Cost check")
        let before = trial.cash
        guard open(&trial, companyID: companyID, site: site, choices: choices, data: data) == .ok else { return nil }
        return ((before - trial.cash) * 100).rounded(.up) / 100
    }

    public static func openingCost(_ s: GameState, companyID: Int, data: GameData) -> Double? {
        guard let (co, bd, w) = context(s, companyID, data) else { return nil }
        var cheapest: (cost: Double, site: Site)?
        for city in data.countries[co.countryCode]?.cities ?? [] {
            var probe = co
            probe.cityID = city.id
            for listing in CompanySetup.locationListings(for: co, cityID: city.id, bd, w) {
                guard let terms = CompanySetup.premisesTerms(probe, listing, data: data, world: w),
                      record(s, co, bd, cityID: city.id, listing: listing, data: data) != nil else { continue }
                let cost = terms.deposit + terms.fitOut
                if cost < cheapest?.cost ?? .infinity {
                    cheapest = (cost, Site(cityID: city.id, cityName: city.name, listing: listing, terms: terms, areaRentPerM2: 0, customersPerDay: 0, sharedShare: 0))
                }
            }
        }
        return cheapest.flatMap { signingCost(s, companyID: companyID, site: $0.site, choices: Choices(), data: data) }
    }

    public static func apply(_ choices: Choices, to s: inout GameState, companyID: Int, building: AssetRef, data: GameData) -> Bool {
        guard let (co, bd, w) = context(s, companyID, data) else { return false }
        let size = Stores.size(squareMetres: s.holdings.record(building).map { s.premises(of: $0).squareMetres } ?? 0, bd)
        var broughtRole: String?
        if let id = choices.bring, let i = s.companyIndex(companyID) {
            var roster = s.staff(of: co)
            if let k = roster.firstIndex(where: { $0.id == id }) {
                roster[k].set(Stores.storeKey, .number(Double(building.id)))
                broughtRole = roster[k].role
                s[staffAt: i] = roster
            }
        }
        if choices.buyMachines {
            for machine in machines(co, bd, w, size: size) where !CompanySetup.buyEquipment(&s, companyID: companyID, equipmentID: machine.id, quantity: Double(machine.count), data: data) {
                return false
            }
        }
        if choices.hireTeam {
            var needs = team(s, co, bd, w, size: size, data: data).map { (role: $0.role, count: $0.count) }
            if let role = broughtRole, let k = needs.firstIndex(where: { $0.role == role }) { needs[k].count -= 1 }
            let before = Set(s.staff(of: co).map(\.id))
            _ = CompanySetup.hireTeam(&s, companyID: companyID, needs: needs, data: data)
            if let i = s.companyIndex(companyID) {
                var roster = s.staff(of: s.companies[i])
                for k in roster.indices where !before.contains(roster[k].id) { roster[k].set(Stores.storeKey, .number(Double(building.id))) }
                s[staffAt: i] = roster
            }
        }
        return true
    }

    public static func open(_ s: inout GameState, companyID: Int, site: Site, choices: Choices, data: GameData) -> CompanySetup.PremisesResult {
        var trial = s
        let result = BusinessLocations.open(&trial, businessID: companyID, cityID: site.cityID, listing: site.listing, pace: choices.pace, data: data)
        guard result == .ok else { return result }
        guard apply(choices, to: &trial, companyID: companyID, building: site.listing.building, data: data) else { return .notEnoughCash }
        s = trial
        return .ok
    }
}
