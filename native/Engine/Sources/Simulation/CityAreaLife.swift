import Foundation
import GameCore
import Businesses
import Countries
import Production
import Property

enum AreaDetail {
    static let value = "avp"
    static let premium = "apm"
    static let flood = "afl"
    static let measures = "ams"
    static let surveyed = "asv"
    static let deposits = "adp"
}

public struct AreaBuildingStatus: Equatable, Sendable {
    public struct Measure: Equatable, Sendable, Identifiable {
        public var measure: AreaMeasure
        public var fitted: Bool
        public var cost: Double

        public var id: String { measure.rawValue }
    }

    public var placeID: String
    public var valuePercent: Int
    public var premiumPercent: Int
    public var risk: AreaRiskReading
    public var measures: [Measure]
    public var deposits: [AreaDeposit]
    public var canSurvey: Bool
    public var surveyCost: Int
}

extension GameState {
    func areaValueShare(_ ref: AssetRef) -> Double { (holdings.record(ref)?.detail[AreaDetail.value]?.double ?? 100) / 100 }

    func areaPremiumShare(_ ref: AssetRef) -> Double { (holdings.record(ref)?.detail[AreaDetail.premium]?.double ?? 100) / 100 }

    func areaStormSeverity(_ ref: AssetRef) -> Double {
        AreaRisk.stormSeverity(1, reading: AreaRiskReading(flood: holdings.record(ref)?.detail[AreaDetail.flood]?.int ?? 0))
    }

    func areaMeasures(_ ref: AssetRef) -> Set<AreaMeasure> {
        Set((holdings.record(ref)?.detail[AreaDetail.measures]?.array ?? []).compactMap { $0.string.flatMap(AreaMeasure.init(rawValue:)) })
    }

    func areaYields(_ ref: AssetRef, recipe: ProductionRecipe?) -> [GoodID: Double] {
        guard let recipe, case .object(let held)? = holdings.record(ref)?.detail[AreaDetail.deposits] else { return [:] }
        let deposits = held.compactMap { (name: String, richness: JSONValue) -> AreaDeposit? in
            AreaResource(rawValue: name).map { AreaDeposit(resource: $0, richness: richness.int, found: false) }
        }
        return Dictionary(recipe.outputs.map { ($0.good, Double(AreaResources.yieldPercent($0.good, deposits: deposits)) / 100) }, uniquingKeysWith: { first, _ in first })
    }

    func areaBuilt() -> [String: CityBuiltExtra] {
        var found: [String: CityBuiltExtra] = [:]
        for record in cityRecords() {
            guard let place = record.detail[BuildingDetail.cityPlace]?.string else { continue }
            let kind = record.detail[BuiltDetail.kind]?.string.flatMap(BuildingKind.init(rawValue:))
            found[place] = CityBuiltExtra(category: kind.flatMap { CityZones.category($0) }, measures: areaMeasures(record.ref))
        }
        return found
    }

    func areaRiseLevels(_ key: String) -> [String: Int] {
        guard case .object(let towns)? = rest[StateKey.areaRise], case .object(let town)? = towns[key], case .object(let streets)? = town["s"] else { return [:] }
        return streets.compactMapValues { $0.int }
    }

    func areaPlaqueStreet(_ key: String) -> String? { rest[StateKey.areaPlaque]?[key].string }

    public func areaReputation(cityID: String, countryCode: String) -> Int {
        let rules = AreaTuning.bundled.reputation
        let here = companies.filter { $0.status.isLive && $0.cityID == cityID && $0.countryCode == countryCode }
        let jobs = here.reduce(0) { $0 + staff(of: $1).count }
        var score = rules.start + min(rules.jobMost, jobs * rules.jobPoints)
        let owned = buildingsOwned().filter { $0.plot.city == cityID && $0.plot.country == countryCode }
        if !owned.isEmpty {
            score += Int(owned.reduce(0) { $0 + $1.condition } / Double(owned.count) - 70) / 2
        }
        return min(100, max(0, score))
    }

    func areaPermitWeeksSaved(cityID: String, countryCode: String) -> Int {
        areaReputation(cityID: cityID, countryCode: countryCode) >= AreaTuning.bundled.reputation.good ? AreaTuning.bundled.reputation.permitWeeksSaved : 0
    }
}

extension GameState {
    mutating func refreshAreaLife(data: GameData, engine: GameEngine) {
        let rules = AreaTuning.bundled
        var groups: [String: [HoldingRecord]] = [:]
        for record in cityRecords() {
            guard let place = record.detail[BuildingDetail.cityPlace]?.string else { continue }
            let parts = place.split(separator: ".").map(String.init)
            if parts.count > 2 { groups[parts[0] + "." + parts[1], default: []].append(record) }
        }
        var covers: [Int: (theft: Double, flood: Double)] = [:]
        for (key, records) in groups.sorted(by: { $0.key < $1.key }) {
            let parts = key.split(separator: ".").map(String.init)
            guard let view = areaView(countryCode: parts[0], cityID: parts[1], engine: engine) else { continue }
            var streets: [String: Int] = areaRiseLevels(key)
            var renovated: [String: Int] = [:]
            var mine: Set<String> = []
            for record in records {
                guard let id = record.detail[BuildingDetail.cityPlace]?.string, let found = view.read.place(id) else { continue }
                let street = CityAreaView.street(found.place.address)
                mine.insert(street)
                if found.place.kind == .house && (record.detail[BuiltDetail.condition]?.double ?? 0) >= 90 { renovated[street, default: 0] += 1 }
            }
            for street in mine.sorted() {
                guard let input = view.riseInput(street: street, renovated: renovated[street] ?? 0) else { continue }
                streets[street] = AreaRise.weekly(level: streets[street] ?? 0, input: input, seed: view.seed)
            }
            var towns: [String: JSONValue] = [:]
            if case .object(let held)? = rest[StateKey.areaRise] { towns = held }
            towns[key] = .object(["s": .object(streets.mapValues { .number(Double($0)) })])
            rest[StateKey.areaRise] = .object(towns)
            for record in records {
                guard let id = record.detail[BuildingDetail.cityPlace]?.string, let site = view.site(id) else { continue }
                let reading = view.risk(id)
                setBuildingDetail(record.ref, AreaDetail.value, .number(Double(view.valuePercent(id))))
                setBuildingDetail(record.ref, AreaDetail.premium, .number(Double(AreaRisk.premiumPercent(reading))))
                setBuildingDetail(record.ref, AreaDetail.flood, .number(Double(reading.flood)))
                let found = AreaResources.deposits(site, surveyed: record.detail[AreaDetail.surveyed]?.bool == true, seed: view.seed)
                setBuildingDetail(record.ref, AreaDetail.deposits, .object(Dictionary(found.map { ($0.resource.rawValue, JSONValue.number(Double($0.richness))) }, uniquingKeysWith: { first, _ in first })))
                if let company = record.usedBy {
                    let bare = view.risk(id, measures: view.built[id]?.measures.subtracting([.alarm]) ?? [])
                    let theft = Double(AreaRisk.premiumPercent(AreaRiskReading(flood: 0, breakIn: bare.breakIn))) / 100
                    let flood = Double(AreaRisk.premiumPercent(AreaRiskReading(flood: bare.flood, breakIn: rules.risk.typicalBreakIn))) / 100
                    covers[company] = (theft, flood)
                }
            }
        }
        for index in companies.indices {
            let company = companies[index]
            if let cover = covers[company.id] {
                companies[index].set(CompanyKey.areaCover, .object(["t": .number(cover.theft), "f": .number(cover.flood)]))
            } else if !company.value(CompanyKey.areaCover).isNull {
                companies[index].set(CompanyKey.areaCover, JSONValue.null)
            }
            let good = areaReputation(cityID: company.cityID, countryCode: company.countryCode) >= rules.reputation.good
            if good || !company.value(CompanyKey.areaStaff).isNull {
                companies[index].set(CompanyKey.areaStaff, good ? .number(rules.reputation.staffPull) : JSONValue.null)
            }
        }
    }

    func areaView(countryCode: String, cityID: String, engine: GameEngine) -> CityAreaView? {
        let key = countryCode + "." + cityID
        guard let base = CityTownCache.shared.town(key, make: {
            engine.cityBaseRead(cityID: cityID, countryCode: countryCode).map(CityFootfall.town)
        }) else { return nil }
        var read = base.read
        var holders: [String: CityHolder] = [:]
        for (place, trade) in cityNeighbours(key) {
            holders[place] = CityHolder(placeID: place, name: "", mine: false, tenure: .lease, trade: trade)
        }
        for holder in localCityHolders() { holders[holder.placeID] = holder }
        for (place, holder) in holders {
            if let at = base.index[place] {
                read.places[at].holder = holder
                read.places[at].status = holder.mine ? .mine : .taken
            }
        }
        return CityAreaView(read: read, built: areaBuilt(), rise: areaRiseLevels(key), plaqueStreet: areaPlaqueStreet(key), week: week)
    }
}

public extension GameEngine {
    func cityAreaView(_ read: CityMapRead) -> CityAreaView {
        let key = read.countryCode + "." + read.cityID
        return CityAreaView(read: read, built: state.areaBuilt(), rise: state.areaRiseLevels(key), plaqueStreet: state.areaPlaqueStreet(key), week: state.week)
    }

    func cityReasons(for placeID: String, in read: CityMapRead) -> [CityReason] {
        cityAreaView(read).reasons(placeID).map { CityReason(good: $0.good, text: $0.text) }
    }

    func areaStatus(_ ref: AssetRef) -> AreaBuildingStatus? {
        guard let record = state.holdings.record(ref), let id = record.detail[BuildingDetail.cityPlace]?.string else { return nil }
        let parts = id.split(separator: ".").map(String.init)
        guard parts.count > 2, let view = state.areaView(countryCode: parts[0], cityID: parts[1], engine: self), let site = view.site(id) else { return nil }
        let fitted = state.areaMeasures(ref)
        let worth = max(state.buildingValue(ref), record.detail[BuildingDetail.value]?.double ?? 0, Double(view.read.place(id)?.place.basePrice ?? 0))
        let surveyed = record.detail[AreaDetail.surveyed]?.bool == true
        let reading = view.risk(id)
        return AreaBuildingStatus(
            placeID: id, valuePercent: view.valuePercent(id), premiumPercent: AreaRisk.premiumPercent(reading), risk: reading,
            measures: AreaMeasure.allCases.map { AreaBuildingStatus.Measure(measure: $0, fitted: fitted.contains($0), cost: AreaRisk.measureCost($0, buildingValue: worth)) },
            deposits: AreaResources.deposits(site, surveyed: surveyed, seed: view.seed),
            canSurvey: !surveyed && site.area == CityArea.countryside.rawValue,
            surveyCost: AreaResources.surveyCost(landM2: site.landM2))
    }

    @discardableResult
    mutating func fitAreaMeasure(_ measure: AreaMeasure, on ref: AssetRef) -> Bool {
        guard let status = areaStatus(ref), let option = status.measures.first(where: { $0.measure == measure }), !option.fitted, state.cash >= option.cost else { return false }
        update { s, d, _ in
            BuildEffects.apply([.pay(option.cost, .repair)], to: &s, name: status.placeID)
            let list = s.areaMeasures(ref).union([measure]).map(\.rawValue).sorted()
            s.setBuildingDetail(ref, AreaDetail.measures, .array(list.map { JSONValue.string($0) }))
        }
        let seen = self
        update { s, d, _ in s.refreshAreaLife(data: d, engine: seen) }
        return true
    }

    @discardableResult
    mutating func surveyLand(_ ref: AssetRef) -> Bool {
        guard let status = areaStatus(ref), status.canSurvey, state.cash >= Double(status.surveyCost) else { return false }
        update { s, _, _ in
            BuildEffects.apply([.pay(Double(status.surveyCost), .repair)], to: &s, name: status.placeID)
            s.setBuildingDetail(ref, AreaDetail.surveyed, .bool(true))
        }
        let seen = self
        update { s, d, _ in s.refreshAreaLife(data: d, engine: seen) }
        return true
    }

    mutating func setAreaPlaque(city key: String, street: String?) {
        guard state.areaPlaqueStreet(key) != street else { return }
        update { s, _, _ in
            var held: [String: JSONValue] = [:]
            if case .object(let found)? = s.rest[StateKey.areaPlaque] { held = found }
            held[key] = street.map { JSONValue.string($0) }
            s.rest[StateKey.areaPlaque] = .object(held)
        }
    }
}
