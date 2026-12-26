import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum CompanySetup {
    public enum StartError: Error, Equatable { case banned(String), notEnoughCash, notAllowedHere, notYetAvailable }

    public static func recommendedSize(_ bd: Trade, city: Country.City, brandStrength: Double = 0) -> Double {
        let target = clamp(jsRound(city.demand * 20) / 20, 0.4, 2.2)
        let tgt = clamp(target, bd.minSize, bd.maxSize)
        let k = clamp(brandStrength * 1.2, 0, 1)
        return max(bd.minSize, jsRound((bd.minSize + (tgt - bd.minSize) * k) * 20) / 20)
    }

    public static func banReason(_ tradeID: String, country: Country) -> String? {
        let b = country.pack["banned"][tradeID]
        return b.isNull ? nil : b.string
    }

    static func generateName(country: Country, family: String, trade: String = "", _ r: inout DeterministicRandom) -> String {
        let endings = country.pack["names"]["companyEnd"]
        let own: [String]
        if endings.object.isEmpty { own = endings.array.map { $0.string } }
        else { own = (endings[family].isNull ? endings["svc"] : endings[family]).array.map { $0.string } }
        let fitted = NameWords.endings(own, country: country.code, family: family, trade: trade)
        let end = fitted.list.isEmpty ? "Group" : r.pick(fitted.list)
        func named(_ stem: String) -> String { fitted.wordFirst ? end + " " + stem : stem + " " + end }
        let roll = r.range(0, 1)
        let lasts = country.lastNames
        if roll < 0.3 && !lasts.isEmpty { return named(r.pick(lasts)) }
        if roll < 0.42 && (family == "svc" || family == "fin") && lasts.count > 1 {
            let a = r.pick(lasts)
            let b = r.pick(lasts.filter { $0 != a })
            return named("\(a) & \(b)")
        }
        let starts = country.companyNameStarts
        if roll < 0.82 { return named(coined(starts, endings: country.pack["names"]["coinEnd"].array.map { $0.string }, &r)) }
        return named(starts.isEmpty ? "Nova" : r.pick(starts))
    }

    public static func suggestedName(tradeID: String, state s: GameState, data: GameData, choice: Int = 0) -> String? {
        guard let bd = data.catalog[tradeID], let country = data.countries[s.homeCountryCode] else { return nil }
        var hash: UInt32 = 2_166_136_261
        for byte in "\(s.seed)|\(s.companies.count)|\(tradeID)\(choice == 0 ? "" : "|\(choice)")".utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        var random = DeterministicRandom(seed: Int(hash))
        return generateName(country: country, family: bd.family, trade: bd.id, &random)
    }

    static func coined(_ starts: [String], endings: [String], _ r: inout DeterministicRandom) -> String {
        let endings = endings.isEmpty ? ["ia", "ex", "ora", "on", "ix"] : endings
        let start = starts.isEmpty ? "Nova" : r.pick(starts)
        return PlaceNames.joined(start, r.pick(endings))
    }

    public enum PremisesResult: Equatable { case ok, notEnoughCash, bad }

    public struct PremisesTerms: Equatable {
        public var rentPerM2Year: Double
        public var monthlyRent: Double
        public var deposit: Double
        public var fitOut: Double
        public var purchasePrice: Double
        public var downPayment: Double
        public var squareMetres: Double
    }

    public static func premisesTerms(_ co: Company, _ listing: Listing, data: GameData, world w: World) -> PremisesTerms? { premisesTerms(co, listing, catalog: data.catalog, world: w) }

    public static func premisesTerms(_ co: Company, _ listing: Listing, catalog: TradeCatalog, world w: World) -> PremisesTerms? {
        guard let bd = catalog[co.type], let kind0 = bd.premisesKind, case let kind = PremisesExtras.isHomeTrade(bd) ? PremisesExtras.placeKind(bd) : kind0,
              let P = catalog.tables.premises[kind], let city = w.city(co) else { return nil }
        let m2 = listing.squareMetres
        let rent0 = P.rentPerM2Year * listing.rentFactor * city.rent * w.inflationIndex
        let rent = m2 > 0 ? w.currency(co).tidy(rent0 * m2 / 12) * 12 / m2 : w.currency(co).tidy(rent0)
        let fit = (catalog.tables.fitOut[kind] ?? 0) * m2
        let price = jsRound(P.pricePerM2 * listing.rentFactor * pow(city.rent, 0.9) * m2 * w.economy.housing)
        return PremisesTerms(rentPerM2Year: rent, monthlyRent: rent * m2 / 12, deposit: rent * m2 / 12 * 3, fitOut: fit, purchasePrice: price, downPayment: price - min(price * 0.75, price * 0.65 * listing.loanShare), squareMetres: m2)
    }

    public static func equipmentPrice(_ e: EquipmentSpec, company co: Company, _ w: World) -> Double {
        if let model = e.vehicleModels?.first, let v = w.catalog.tables.vehicles[model] { return EquipmentMarket.newVehiclePrice(model, v, company: co, w) }
        return EquipmentMarket.newMachinePrice(e, company: co, w)
    }

    static func opensTheTrade(_ e: EquipmentSpec, _ bd: Trade, tables: TradeTables) -> Bool {
        e.opensTheTrade || PersonalEquipment.rule(bd, e, tables: tables) != nil
    }

    public static func standardEquipment(_ bd: Trade, size: Double) -> [String: Double] {
        var out: [String: Double] = [:]
        for e in bd.equipment where e.standardCount > 0 { out[e.id] = max(1, jsRound(e.standardCount * size)) }
        return out
    }

    public static func standardStaff(_ bd: Trade, size: Double) -> [(role: String, count: Int)] {
        var base: [(role: String, count: Int)] = bd.standardStaff.map { (role: $0.role, count: Int(max(1, jsRound($0.count * size)))) }
        if size <= 0.6 {
            base = bd.standardStaff.enumerated().map { (i, s) in (role: s.role, count: i == 0 ? Int(max(1, jsRound(s.count * size))) : Int(max(0, jsRound(s.count * size)))) }
        }
        return base
    }

    static func ownerFillsPost(_ co: Company, _ bd: Trade) -> Bool {
        bd.ownerFillsFirstPost && !FarmFactory.handles(bd.id) && co.managerID == nil && co.ownerHours >= 20
    }

    public static func minimumTeam(_ co: Company, _ bd: Trade) -> (role: String, count: Int)? {
        guard !bd.hasTrait("noStaff"), bd.family != "rent", let first = openingStaff(bd, co, size: co.size).first else { return nil }
        return (first.role, max(0, first.count - (ownerFillsPost(co, bd) ? 1 : 0)))
    }

    static func openingStaff(_ bd: Trade, _ co: Company, size: Double) -> [(role: String, count: Int)] {
        var team = standardStaff(bd, size: size)
        if FarmFactory.handles(bd.id) && !team.isEmpty { team[0].count = max(team[0].count, FarmFactory.recipes(for: co).reduce(0) { $0 + $1.workers }) }
        return team
    }

    @discardableResult
    public static func buyEquipment(_ s: inout GameState, companyID: Int, equipmentID: String, quantity q: Double, data: GameData) -> Bool {
        guard let market = data.marketPurchasing, s.companyIndex(companyID) != nil else { return false }
        let wanted = Int(saturating: q.rounded(.up))
        guard wanted > 0 else { return false }
        return market.buyMachines(&s, businessID: companyID, equipmentID: equipmentID, quantity: wanted, data: data) == wanted
    }

    public static func vehicleRecord(_ s: inout GameState, _ e: EquipmentSpec, model: String, modelName: String, price: Double, leaseMonthly: Double? = nil, data: GameData, currency: Currency) -> JSONValue {
        let year = GameCalendar.year(week: s.week)
        let leased = leaseMonthly != nil
        let warranty = EquipmentUnits.warrantyYears(kind: "veh", vehicleModel: model, class: 1, price: price, tables: data.catalog.tables, currency: currency)
        var record: JSONValue = .object(["id": .number(Double(s.makeID())), "eq": .string(e.id), "model": .string(model), "cost": .number(price), "bv": .number(leased ? 0 : price), "cond": 1, "km": 0,
                                         "mode": .string(leased ? "lease" : "own"), "loan": 0, "name": .string(modelName), "rel": 1, "yr": .number(Double(year)), "src": .string(leased ? "lease" : "new"),
                                         "vis": 1, "c0": 1, "down": 0, "warr": .number(Double(s.week) + (leased ? 156 : warranty * 52))])
        if let monthly = leaseMonthly { record["lease"] = .number(monthly) }
        return record
    }

    public static func afterMachinesBought(_ s: inout GameState, businessID: Int, equipmentID: String, quantity: Int, data: GameData) {
        guard let i = s.companyIndex(businessID), let bd = data.catalog[s.companies[i].type] else { return }
        EquipmentUnits.syncCondition(&s, companyIndex: i, equipmentID: equipmentID)
        SpecialFamilies.afterBuy(&s, companyIndex: i, bd, equipmentID: equipmentID, quantity: Double(quantity))
    }

    @discardableResult
    static func addLeasedVehicle(_ s: inout GameState, companyIndex i: Int, _ e: EquipmentSpec, model: String, modelName: String, price: Double, data: GameData) -> Bool {
        let currency = World(state: s, data: data).currency(s.companies[i])
        let record = vehicleRecord(&s, e, model: model, modelName: modelName, price: price, leaseMonthly: jsRound(price * 0.0215), data: data, currency: currency)
        s.setVehicles(s.vehicles(of: s.companies[i].id) + [record], for: s.companies[i].id)
        return true
    }

    public static func create(_ s: inout GameState, tradeID: String, cityID: String, size: Double? = nil, name: String? = nil,
                              countryCode: String? = nil, data: GameData, context: FinanceContext, financedDeposit: Double? = nil, shareCapital: Double? = nil) -> Result<Int, StartError> {
        guard let bd = data.catalog[tradeID] else { return .failure(.notAllowedHere) }
        let code = countryCode ?? s.homeCountryCode
        guard let country = data.countries[code], let city = country.city(cityID) ?? country.cities.first else { return .failure(.notAllowedHere) }
        if let reason = banReason(tradeID, country: country) { return .failure(.banned(reason)) }
        let currency = context.currency(code, s)
        let abroad = code != s.homeCountryCode
        let abroadFee = foreignEntryFee(bd, countryCode: code, state: s, data: data, context: context)
        let upfront = financedDeposit ?? (country.registrationFee + abroadFee)
        if abroad && s.cash < (financedDeposit ?? abroadFee) + currency.scaledPrice(50000) { return .failure(.notEnoughCash) }
        let capital = shareCapital ?? country.shareCapitalMinimum
        if s.cash < capital + upfront { return .failure(.notEnoughCash) }
        let chosenSize = size ?? recommendedSize(bd, city: city)
        var co = Company(raw: [:])
        co.id = s.makeID()
        co.type = tradeID; co.countryCode = code
        co.name = name ?? generateName(country: country, family: bd.family, trade: bd.id, &s.random)
        co.cityID = city.id; co.size = chosenSize; co.status = .setup
        co.foundedWeek = s.week; co.openedWeek = nil; co.ownership = 100
        co.set(CompanyKey.shareholders, .array([])); co.set(CompanyKey.documents, .object([:]))
                co.set(CompanyKey.authority, Authority.initialAuth)
        co.set(CompanyKey.marketing, .object([:])); co.awareness = 25
        var knob: [String: JSONValue] = [:]
        for k in bd.knobs { knob[k.id] = .number(Double(k.defaultIndex)) }
        co.set(CompanyKey.knobs, .object(knob))
        co.priceLevel = 0; co.ownerHours = 40; co.reputation = 45; co.quality = 45; co.ownerSkill = 40
        co.set("bid", 1); co.inventory = 0
        co.activity = ActivityFigures(); co.set(CompanyKey.modifiers, .array([]));
        co.set(CompanyKey.insurance, .object([:])); co.set(CompanyKey.flags, .object([OpeningChecklist.newStepsKey: .number(1)])); co.set(CompanyKey.tradeModel, .object([:]))
        co.set("capital", 0); co.set("inj", 0)
        co.set("unitsW", 0); co.set("mgrQ", 0); co.set("eqc", 1); co.set("books", 0.5); co.set("group", 0)
        SalesItems.startNothingOffered(&co, bd)
        co.awareness = min(co.awareness, 10)
        s.companies.append(co)
        let i = s.companies.count - 1
        let id = co.id
        if financedDeposit == nil { Payments.playerPays(&s, country.registrationFee, label: "Registration of \(co.name)", companyID: id) }
        Payments.recordInvestment(&s, companyID: id, amount: capital)
        s.companies[i].shareCapital = capital
        if abroad && financedDeposit == nil { Payments.playerPays(&s, abroadFee, label: "Local representative, travel and legal counsel abroad", companyID: id) }
        let used = CapacityModel.ownerHoursCommitted(s, except: id)
        let hours = max(0, (min(s.companies[i].ownerHours, 80 - used, max(10, 55 - used)) / 5).rounded(.down) * 5)
        s.companies[i].ownerHours = hours
        return .success(id)
    }

    public static func foreignEntryFee(_ bd: Trade, countryCode code: String, state s: GameState, data: GameData, context: FinanceContext) -> Double {
        guard code != s.homeCountryCode else { return 0 }
        return jsRound(Luxury.abroadFee(Ambitions.abroadFee(context.currency(code, s).scaledPrice(220000 + bd.openingCost * 1.5), s, data), s))
    }

    public struct Estimate: Equatable {
        public var documents = 0.0, equipment = 0.0, vehicles = 0.0, premises = 0.0, stock = 0.0, firstPayroll = 0.0, buffer = 0.0
        public var requiredEquipment = 0.0, requiredVehicles = 0.0
        public var requiredEquipmentUpfront = 0.0
        public var premisesLeast = 0.0
        public var minimumPayroll = 0.0
        public var coreHeads = 0, heads = 0
        public var premisesFitOut = 0.0
        public var monthlyRent = 0.0
        public var property = 0.0
        public var registration = 0.0, shareCapital = 0.0, abroad = 0.0
        public var wait = 0.0
        public var minimumToOpen: Double { documents + premisesLeast + property + wait + registration + shareCapital + abroad + requiredEquipmentUpfront + requiredVehicles }
        public var total: Double { documents + equipment + vehicles + premises + stock + firstPayroll + buffer + property + registration + abroad + wait }
        public var personalOutlay: Double { registration + shareCapital + abroad }
    }

    public static func estimate(tradeID: String, cityID: String, size: Double, countryCode: String? = nil, state s: GameState, data: GameData) -> Estimate? {
        guard let bd = data.catalog[tradeID] else { return nil }
        let code = countryCode ?? s.homeCountryCode
        guard let country = data.countries[code], let city = country.city(cityID) ?? country.cities.first else { return nil }
        var tmp = s
        tmp.cash = max(tmp.cash, 1e12)
        let cx = FinanceContext(countries: data.countries, trades: data.catalog)
        let result = create(&tmp, tradeID: tradeID, cityID: city.id, size: size, name: "tmp", countryCode: code, data: data, context: cx)
        guard case .success(let id) = result, let i = tmp.companyIndex(id) else { return nil }
        let co = tmp.companies[i]
        let w = World(state: tmp, data: data)
        var r = Estimate()
        var monthlyRent = 0.0
        for d in Documents.needed(co, bd, w) { r.documents += Documents.cost(d, company: co, bd, w) }
        let need = standardEquipment(bd, size: size)
        for e in bd.equipment {
            let q = need[e.id] ?? (e.isRequired ? 1 : 0)
            if q <= 0 { continue }
            let total = equipmentPrice(e, company: co, w) * q
            if e.vehicleModels != nil {
                r.vehicles += total
                if opensTheTrade(e, bd, tables: data.catalog.tables) { r.requiredVehicles += total }
            } else {
                r.equipment += total
                if opensTheTrade(e, bd, tables: data.catalog.tables) {
                    r.requiredEquipment += total
                    r.requiredEquipmentUpfront += total
                }
            }
        }
        let lineCost = FarmFactory.lineCost(tmp, co)
        r.equipment += lineCost
        r.requiredEquipment += lineCost
        r.requiredEquipmentUpfront += lineCost
        if let kind = bd.premisesKind, let P = data.catalog.tables.premises[kind], bd.premisesM2 > 0 {
            let m2 = jsRound(bd.premisesM2 * size)
            let rent = P.rentPerM2Year * city.rent * w.inflationIndex
            r.premises = rent * m2 / 12 * 3 + (data.catalog.tables.fitOut[kind] ?? 0) * m2
            r.premisesFitOut = (data.catalog.tables.fitOut[kind] ?? 0) * m2
            monthlyRent = rent * m2 / 12
            let least = listings(for: co, bd, w).compactMap { l in premisesTerms(co, l, catalog: data.catalog, world: w).map { $0.deposit + $0.fitOut } }.min()
            r.premisesLeast = min(r.premises, least ?? r.premises)
        }
        r.stock = bd.id == CarDealer.tradeID ? CarDealer.stockBudget(co, bd, tmp, data) : OpeningChecklist.initialStockCost(co, bd, w)
        for (i, st) in bd.standardStaff.enumerated() {
            let needed = FarmFactory.handles(bd.id) && i == 0 ? max(st.count, Double(FarmFactory.recipes(for: co).reduce(0) { $0 + $1.workers })) : st.count
            let n = (i == 0 && bd.ownerFillsFirstPost && !FarmFactory.handles(bd.id)) ? max(0, needed - 1) : needed
            let cost = n * Wages.market(role: st.role, company: co, state: tmp, data: data) * country.employerCostFactor
            r.firstPayroll += cost
            if i == 0 {
                r.minimumPayroll += cost
            }
        }
        for (i, st) in openingStaff(bd, co, size: size).enumerated() {
            let n: Int = i == 0 && ownerFillsPost(co, bd) ? max(0, st.count - 1) : st.count
            r.heads += n
            if i == 0 { r.coreHeads = n }
        }
        r.buffer = bd.weeklyFixedCosts * 6 * pow(size, 0.9) * city.rent * 0.5 + SpecialFamilies.extraStartupBuffer(bd, size: size, country: country)
        RentalFinance.addEstimate(&r, bd, size: size, city: city, currency: w.currency(co), tmp, w)
        if bd.family == "project" && !bd.hasTrait("dev") { r.buffer *= 3.5 }
        let cur = Currency(country: country, rates: w.rates)
        func round(_ v: Double) -> Double { v == 0 ? 0 : Currency.nicePrice(v / cur.rate) * cur.rate }
        r.documents = round(r.documents); r.equipment = round(r.equipment); r.vehicles = round(r.vehicles); r.premises = round(r.premises)
        r.premisesFitOut = min(r.premises, round(r.premisesFitOut)); r.monthlyRent = round(monthlyRent); r.premisesLeast = min(r.premises, round(r.premisesLeast))
        r.requiredEquipment = round(r.requiredEquipment); r.requiredEquipmentUpfront = round(r.requiredEquipmentUpfront); r.requiredVehicles = round(r.requiredVehicles); r.minimumPayroll = round(r.minimumPayroll)
        r.stock = round(r.stock); r.firstPayroll = round(r.firstPayroll); r.buffer = round(r.buffer); r.property = round(r.property)
        r.registration = country.registrationFee; r.shareCapital = country.shareCapitalMinimum
        if code != s.homeCountryCode { r.abroad = Luxury.abroadFee(Ambitions.abroadFee(cur.scaledPrice(220000 + bd.openingCost * 1.5), s, data), s) }
        return r
    }

    public struct SetupOptions: Equatable, Sendable {
        public enum Team: String, Equatable, Sendable { case minimum, standard }
        public var team: Team = .standard
        public var optionalEquipment = false
        public var payrollMonthsReserve: Double? = nil
        public var equipmentInPlace = false
        public var teamInPlace = false
        public var applyDocuments = true
        public var autoPremises = true
        public var buyProperty = true
        public init(team: Team = .standard, optionalEquipment: Bool = false, payrollMonthsReserve: Double? = nil, equipmentInPlace: Bool = false, teamInPlace: Bool = false) {
            self.team = team; self.optionalEquipment = optionalEquipment; self.payrollMonthsReserve = payrollMonthsReserve
            self.equipmentInPlace = equipmentInPlace; self.teamInPlace = teamInPlace
        }
        public static let careful = SetupOptions(team: .minimum, optionalEquipment: false, payrollMonthsReserve: 2)
    }

    public struct SetupSkipped: Equatable, Sendable, Identifiable {
        public enum Kind: String, Equatable, Sendable { case staff, equipment, vehicle }
        public var id: String
        public var kind: Kind
        public var title: String
        public var count: Int
        public var cost: Double
        public var reason: String
    }

    public struct SetupReport: Equatable, Sendable {
        public var log: [String] = []
        public var skipped: [SetupSkipped] = []
        public init(log: [String] = [], skipped: [SetupSkipped] = []) { self.log = log; self.skipped = skipped }
    }

    public static func quickSetup(_ s: inout GameState, companyID: Int, data: GameData, faithfulHiring: Bool = false) -> [String] {
        quickSetupReport(&s, companyID: companyID, data: data, faithfulHiring: faithfulHiring, options: SetupOptions()).log
    }

    public static func quickSetupReport(_ s: inout GameState, companyID: Int, data: GameData, faithfulHiring: Bool = false, options: SetupOptions) -> SetupReport {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] else { return SetupReport(log: ["unknown company"]) }
        var rep = SetupReport()
        let w = World(state: s, data: data)
        for d in Documents.needed(s.companies[i], bd, w) where options.applyDocuments {
            let st = s.companies[i].value(CompanyKey.documents)[d]["st"].string
            if st == "ok" || st == "applied" { continue }
            let r = Documents.apply(d, companyID: companyID, state: &s, data: data)
            if r != .ok && r != .alreadyHeld { rep.log.append("document \(d): \(r)") }
        }
        if options.autoPremises, let kind = bd.premisesKind, kind != "none", kind != "home", !s.premises(of: s.companies[i]).hasPlace {
            let ls = listings(for: s.companies[i], bd, World(state: s, data: data))
            if ls.count > 2 {
                let r = setPremises(&s, companyID: companyID, listing: ls[2], data: data)
                if r != .ok { rep.log.append("premises: \(r)") }
            }
        }
        let need = standardEquipment(bd, size: s.companies[i].size)
        for e in bd.equipment.filter({ $0.vehicleModels == nil }) + bd.equipment.filter({ $0.vehicleModels != nil }) {
            let q = need[e.id] ?? (e.isRequired ? 1 : 0)
            if q <= 0 || options.equipmentInPlace { continue }
            if !options.optionalEquipment && !opensTheTrade(e, bd, tables: data.catalog.tables) {
                let each = equipmentPrice(e, company: s.companies[i], w)
                rep.skipped.append(SetupSkipped(id: "eq:\(e.id)", kind: e.vehicleModels == nil ? .equipment : .vehicle, title: e.name, count: Int(q), cost: each * q,
                                                reason: "Not needed to open; buy it when the business can carry it."))
                continue
            }
            var qq = q
            var ok = buyEquipment(&s, companyID: companyID, equipmentID: e.id, quantity: qq, data: data)
            while !ok && qq > 1 { qq = max(1, (qq / 2).rounded(.down)); ok = buyEquipment(&s, companyID: companyID, equipmentID: e.id, quantity: qq, data: data) }
            if !ok { rep.log.append("equipment \(e.id): not enough cash") }
        }
        if FarmFactory.handles(bd.id) && !options.equipmentInPlace && !FarmFactory.setUpLines(&s, companyID: companyID) { rep.log.append("production line: not set up") }
        if options.buyProperty { RentalFinance.buyFirstProperty(&s, companyID: companyID, data: data, log: &rep.log) }
        if !bd.hasTrait("noStaff") && bd.family != "rent" && !options.teamInPlace {
            hireStandardTeam(&s, companyID: companyID, bd: bd, data: data, faithfulHiring: faithfulHiring, options: options, report: &rep)
        }
        RentalFinance.finishSetup(&s, companyID: companyID, data: data)
        if !options.teamInPlace, let j = s.companyIndex(companyID) { OpeningChecklist.orderStock(&s, companyIndex: j, data: data) }
        return rep
    }

    private static func carries(_ state: GameState, _ co: Company, cash: Double, extraMonthly extra: Double, months: Double, instalments: Double) -> Bool {
        let payroll = state.staff(of: co).reduce(0.0) { $0 + $1.monthlyWage * $1.partTimeShare }
        let rent = state.premises(of: co).rentPerM2Year
        return cash >= (payroll * 1.12 + extra + rent) * months + rent + instalments
    }

    private static func hireOne(_ s: inout GameState, companyID: Int, role: String, data: GameData, faithfulHiring: Bool) -> Bool? {
        guard let i = s.companyIndex(companyID) else { return nil }
        let found = Hiring.search(role: role, company: s.companies[i], mode: .network, faces: false, state: &s, data: data)
        guard !found.isEmpty else { return nil }
        let pick: Person?
        if faithfulHiring {
            let cands = found.sorted { $0.askingMonthlyWage < $1.askingMonthlyWage }
            pick = cands[cands.count / 2]
        } else if AutoHire.hireWorker(role: role, companyID: companyID, candidates: found, state: &s, data: data) != nil {
            return true
        } else {
            pick = found.min(by: { $0.askingMonthlyWage < $1.askingMonthlyWage })
        }
        guard let pick else { return false }
        let w = World(state: s, data: data)
        let offer = w.currency(s.companies[i]).roundedStep(Hiring.askInThisTalk(pick, company: s.companies[i], state: s, data: data) * 1.02, about: 100)
        return Hiring.hire(pick.id, into: companyID, monthlyWage: offer, state: &s, data: data) == .ok
    }

    public static func hireTeam(_ s: inout GameState, companyID: Int, needs: [(role: String, count: Int)], data: GameData) -> Int {
        var hired = 0
        for need in needs {
            var left = need.count
            var attempts = 0
            while left > 0 && attempts < need.count + 4 {
                attempts += 1
                guard let ok = hireOne(&s, companyID: companyID, role: need.role, data: data, faithfulHiring: false) else { break }
                if ok { left -= 1; hired += 1 }
            }
        }
        return hired
    }

    private static func hireStandardTeam(_ s: inout GameState, companyID: Int, bd: Trade, data: GameData, faithfulHiring: Bool, options: SetupOptions, report rep: inout SetupReport) {
        guard let i = s.companyIndex(companyID) else { return }
        let w = World(state: s, data: data)
        let factor = w.country(s.companies[i]).employerCostFactor
        for (idx, st) in openingStaff(bd, s.companies[i], size: s.companies[i].size).enumerated() {
            let have = s[staffAt: i].filter { $0.role == st.role }.count
            var n = st.count - have
            if idx == 0 && ownerFillsPost(s.companies[i], bd) { n = max(0, n - 1) }
            let roleName = data.catalog.tables.roles[st.role]?.name ?? st.role
            let wage = Wages.market(role: st.role, company: s.companies[i], state: s, data: data) * factor
            if options.team == .minimum && idx > 0 {
                if n > 0 { rep.skipped.append(SetupSkipped(id: "staff:\(st.role)", kind: .staff, title: roleName, count: n, cost: wage * Double(n), reason: "Not needed to open; hire when the money is coming in.")) }
                continue
            }
            var attempts = 0; let allowed = faithfulHiring || FarmFactory.handles(bd.id) ? max(6, n) : idx == 0 ? max(6, n + 4) : 6
            while n > 0 && attempts < allowed {
                if let months = options.payrollMonthsReserve, !carries(s, s.companies[i], cash: s.cash, extraMonthly: wage, months: months, instalments: s.loans(onAssetsOf: companyID).reduce(0.0) { $0 + $1.monthlyPayment }) {
                    rep.skipped.append(SetupSkipped(id: "staff:\(st.role)", kind: .staff, title: roleName, count: n, cost: wage * Double(n),
                                                    reason: "Your account does not yet cover \(Int(months)) months of this wage."))
                    n = 0
                    break
                }
                attempts += 1
                guard let hired = hireOne(&s, companyID: companyID, role: st.role, data: data, faithfulHiring: faithfulHiring) else { break }
                if hired { n -= 1 }
            }
            if n > 0 { rep.log.append("hire \(st.role): \(n) missing") }
        }
    }
}
