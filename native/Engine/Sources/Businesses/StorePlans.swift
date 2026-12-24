import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum StorePlans {
    public enum Year: String, CaseIterable, Sendable {
        case bad, normal, good
        var demandFactor: Double { self == .bad ? 0.75 : self == .good ? 1.25 : 1 }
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
        public var fitOutCost: Double
        public var deposit: Double
        public var machines: [Machine]
        public var team: [Role]
        public var machineCost: Double { machines.reduce(0) { $0 + $1.cost } }
        public var people: Int { team.reduce(0) { $0 + $1.count } }
        public var monthlyWages: Double { team.reduce(0) { $0 + $1.monthlyWage * Double($1.count) } }
    }

    public struct Forecast: Equatable, Sendable {
        public var upfront: Double
        public var monthly: [Double]
        public var cumulative: [Double]
        public var paybackMonth: Int? { cumulative.firstIndex { $0 >= 0 }.map { $0 + 1 } }
    }

    static let weeksPerMonth = 52.0 / 12
    static let forecastMonths = 24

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
                    suppliesShare: GoodsFlow.availability(s, co, bd, w), bigger: bigger, biggerExtraPerDay: extra, biggerCost: cost, biggerWeeks: weeks)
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
        let machines: [Machine] = Stores.countedEquipment(bd).compactMap { e in
            let n = Stores.equipmentNeed(e, size: size)
            return n > 0 ? Machine(id: e.id, name: e.name, count: n, cost: CompanySetup.equipmentPrice(e, company: co, w) * Double(n)) : nil
        }
        let factor = w.country(co).employerCostFactor
        let team: [Role] = bd.hasTrait("noStaff") ? [] : Stores.staffNeed(bd, size: size).filter { $0.count > 0 }.map { need in
            Role(role: need.role, name: data.catalog.tables.roles[need.role]?.name ?? need.role, count: need.count,
                 monthlyWage: Wages.market(role: need.role, company: co, state: s, data: data) * factor)
        }
        return Preparation(fitOutWeeks: Stores.fitOutWeeks(kind: kind, squareMetres: site.listing.squareMetres, pace: pace),
                           fitOutCost: site.terms.fitOut * pace.costFactor, deposit: site.terms.deposit, machines: machines, team: team)
    }

    public static func forecast(_ s: GameState, companyID: Int, site: Site, pace: Stores.FitOutPace, buy: Bool, year: Year, data: GameData) -> Forecast? {
        guard let (co, bd, _) = context(s, companyID, data), let prep = preparation(s, companyID: companyID, site: site, pace: pace, data: data),
              let record = record(s, co, bd, cityID: site.cityID, listing: site.listing, data: data) else { return nil }
        let upfront = (buy ? site.terms.downPayment : prep.deposit) + prep.fitOutCost + prep.machineCost
        let last = co.lastWeek
        let served = min(last.demand, last.capacity)
        let realised = served > 0 ? clamp(last.units / served, 0.3, 1) : 1
        let rentWeekly = (buy ? 0 : site.terms.monthlyRent) / weeksPerMonth
        let repayWeekly = buy ? (site.terms.purchasePrice - site.terms.downPayment) / 180 / weeksPerMonth : 0
        let wagesWeekly = prep.monthlyWages / weeksPerMonth
        var trial = s
        trial.economy.demand *= year.demandFactor
        let w = World(state: trial, data: data)
        let outlook = Stores.prospect(record, co, bd, w)
        let full = ownVolume(co, bd, w).proven * outlook.share
        let room = Stores.unit(co, bd, w, squareMetres: site.listing.squareMetres)
        let price = Pricing.ticket(co, bd, w)
        let margin = price * max(0, 1 - CompanyWeek.costRate(co, bd, w, state: trial) / Pricing.markup(co, bd, w))
        let cityOverhead = bd.fixedWeekly * pow(Stores.size(squareMetres: site.listing.squareMetres, bd), 0.6)
            * CompanyCosts.overheadIndex(w.countries.city(site.cityID, preferring: co.countryCode)?.city) * w.inflationIndex
        var monthly: [Double] = []
        var cumulative: [Double] = []
        var total = -upfront
        for month in 0..<forecastMonths {
            let weeks = Int((Double(month) + 0.5) * weeksPerMonth)
            var money = -rentWeekly - repayWeekly
            if weeks >= prep.fitOutWeeks {
                let units = min(full * Stores.known(weeksOpen: weeks - prep.fitOutWeeks), room) * realised
                money += units * margin - wagesWeekly - cityOverhead
            }
            money *= weeksPerMonth
            total += money
            monthly.append(money)
            cumulative.append(total)
        }
        return Forecast(upfront: upfront, monthly: monthly, cumulative: cumulative)
    }

    public static func open(_ s: inout GameState, companyID: Int, site: Site, pace: Stores.FitOutPace, buyMachines: Bool, hireTeam: Bool, data: GameData) -> CompanySetup.PremisesResult {
        guard let prep = preparation(s, companyID: companyID, site: site, pace: pace, data: data) else { return .bad }
        var trial = s
        let result = BusinessLocations.open(&trial, businessID: companyID, cityID: site.cityID, listing: site.listing, pace: pace, data: data)
        guard result == .ok else { return result }
        if buyMachines {
            for machine in prep.machines where !CompanySetup.buyEquipment(&trial, companyID: companyID, equipmentID: machine.id, quantity: Double(machine.count), data: data) {
                return .notEnoughCash
            }
        }
        if hireTeam { _ = CompanySetup.hireTeam(&trial, companyID: companyID, needs: prep.team.map { (role: $0.role, count: $0.count) }, data: data) }
        s = trial
        return .ok
    }
}
