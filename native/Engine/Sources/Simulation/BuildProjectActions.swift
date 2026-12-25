import Foundation
import GameCore
import Finance
import Property

extension BuildRules {
    func buildCandidate(_ s: inout GameState, plotRef: AssetRef, kind: BuildingKind, floors: Int, luxury: Int, mode: ConstructionMode) -> Result<ConstructionProject, BuildRefusal> {
        guard let plot = s.plot(plotRef) else { return .failure(.plotNotOwned) }
        guard !s.isFrozen(plotRef) else { return .failure(.assetFrozen) }
        guard s.buildProject(onPlot: plot) == nil else { return .failure(.plotBusy) }
        guard !s.isPlotLetOrOffered(plotRef, world: s.marketWorld) else { return .failure(.plotLet) }
        if plot.zoned == true {
            if let why = fitRefusal(s, kind: kind, plot: plot, of: plotRef) { return .failure(.zone(why)) }
            if let why = s.flatsRefusal(kind, plot: plot, of: plotRef, floors: floors) { return .failure(.zone(why)) }
        } else {
            guard plot.fits(kind, tuning: property) else { return .failure(.plotTooSmall) }
        }
        let range = s.floorRange(kind, plot: plot, of: plotRef, tuning: property(in: plot.country))
        guard range.contains(floors), (1...3).contains(luxury) else { return .failure(.wrongFloors) }
        if plot.zoned != true {
            let intended = s.intendedKind(ofPlot: plotRef) ?? kind
            guard property.spec(for: kind).landPriceFactor <= property.spec(for: intended).landPriceFactor else { return .failure(.landTypeMismatch) }
        }
        var site = plot
        site.compact = plot.fits(kind, tuning: property) ? nil : true
        guard let project = ConstructionCompletion.newProject(id: s.makeID(), owner: s.playerOwner, plot: site, kind: kind, floors: floors, luxury: luxury, mode: mode, floorRange: range, tuning: property(in: plot.country)) else { return .failure(.notAllowedHere) }
        return .success(project)
    }

    func upgradeCandidate(_ s: inout GameState, buildingRef: AssetRef, scope: ConstructionScope, luxury: Int?, mode: ConstructionMode) -> Result<ConstructionProject, BuildRefusal> {
        guard let building = s.building(buildingRef) else { return .failure(.buildingNotOwned) }
        guard !s.isFrozen(buildingRef) else { return .failure(.assetFrozen) }
        guard s.buildProject(upgrading: building.id) == nil else { return .failure(.projectBusy) }
        let target = luxury ?? building.luxury
        guard let project = ConstructionCompletion.upgradeProject(id: s.makeID(), for: building, scope: scope, luxury: target, mode: mode, floorRange: s.floorRange(building.kind, plot: building.plot, of: buildingRef, tuning: property(in: building.plot.country)), tuning: property(in: building.plot.country)) else { return .failure(.notAllowedHere) }
        return .success(project)
    }

    func startBuild(_ s: inout GameState, plotRef: AssetRef, kind: BuildingKind, floors: Int, luxury: Int, mode: ConstructionMode) -> Result<Int, BuildRefusal> {
        buildCandidate(&s, plotRef: plotRef, kind: kind, floors: floors, luxury: luxury, mode: mode).flatMap { begin(&s, project: $0) }
    }

    func upgradeBuilding(_ s: inout GameState, buildingRef: AssetRef, scope: ConstructionScope, luxury: Int?, mode: ConstructionMode) -> Result<Int, BuildRefusal> {
        upgradeCandidate(&s, buildingRef: buildingRef, scope: scope, luxury: luxury, mode: mode).flatMap { begin(&s, project: $0) }
    }

    func begin(_ s: inout GameState, project: ConstructionProject) -> Result<Int, BuildRefusal> {
        var (started, effects) = ConstructionRules.start(project)
        started.permitWeeksLeft = s.permitWeeks(started.permitWeeksLeft, city: started.plot.city, country: started.plot.country)
        guard effects.isEmpty || s.cash >= BuildEffects.upfrontCost(effects) else { return .failure(.notEnoughCash) }
        BuildEffects.apply(effects, to: &s, name: BuildProjectNames.name(started), country: started.plot.country)
        s.save(BuildProjectRecord(project: started, crewIDs: []))
        return .success(started.id)
    }

    func assignBuildCrew(_ s: inout GameState, projectID: Int, personIDs: [Int]) -> Result<Void, BuildRefusal> {
        guard var record = s.buildProject(projectID) else { return .failure(.projectNotFound) }
        let taken = s.crewIDsInUse(except: projectID)
        for id in personIDs {
            guard s.builder(personID: id) != nil else { return .failure(.notABuilder) }
            guard !taken.contains(id) else { return .failure(.crewTaken) }
        }
        record.crewIDs = Array(Set(personIDs)).sorted()
        s.save(record)
        return .success(())
    }
}

enum BuildProjectNames {
    static func title(_ project: ConstructionProject) -> String {
        let kind = project.kind.rawValue
        switch project.scope {
        case .newBuilding: return "New \(kind) in \(project.plot.district)"
        default: return "\(kind.capitalized) upgrade in \(project.plot.district)"
        }
    }

    static func name(_ project: ConstructionProject) -> String {
        let kind = project.kind.rawValue
        switch project.scope {
        case .newBuilding: return "the new \(kind) in \(project.plot.district)"
        default: return "the \(kind) upgrade in \(project.plot.district)"
        }
    }
}

public extension GameEngine {
    @discardableResult
    mutating func startBuild(plot: AssetRef, kind: BuildingKind, floors: Int, luxury: Int = 1, mode: ConstructionMode) -> Result<Int, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        return holdingBigPurchaseDuringGrace(refused: .failure(.graceHold)) { engine in
            var result: Result<Int, BuildRefusal> = .failure(.plotNotOwned)
            engine.update { s, _, _ in result = rules.startBuild(&s, plotRef: plot, kind: kind, floors: floors, luxury: luxury, mode: mode) }
            return result
        }
    }

    @discardableResult
    mutating func upgradeBuilding(_ building: AssetRef, scope: ConstructionScope, luxury: Int? = nil, mode: ConstructionMode) -> Result<Int, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        return holdingBigPurchaseDuringGrace(refused: .failure(.graceHold)) { engine in
            var result: Result<Int, BuildRefusal> = .failure(.buildingNotOwned)
            engine.update { s, _, _ in result = rules.upgradeBuilding(&s, buildingRef: building, scope: scope, luxury: luxury, mode: mode) }
            return result
        }
    }

    @discardableResult
    mutating func assignBuildCrew(projectID: Int, personIDs: [Int]) -> Result<Void, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Void, BuildRefusal> = .failure(.projectNotFound)
        update { s, _, _ in result = rules.assignBuildCrew(&s, projectID: projectID, personIDs: personIDs) }
        return result
    }

    @discardableResult
    mutating func hireBuilder(name: String, monthlyWage: Double? = nil) -> Int {
        let rules = BuildRules(state: state, data: data)
        var id = 0
        update { s, _, _ in
            id = s.makeID()
            let wage = monthlyWage ?? rules.property.crewWeeklyWage * 52 / 12
            s.hireBuilder(personID: id, name: name, monthlyWage: wage)
        }
        return id
    }

    @discardableResult
    mutating func dismissBuilder(personID: Int) -> Bool {
        var done = false
        update { s, _, _ in
            done = s.dismissBuilder(personID: personID)
            if done {
                for var record in s.buildProjects where record.crewIDs.contains(personID) {
                    record.crewIDs.removeAll { $0 == personID }
                    s.save(record)
                }
            }
        }
        return done
    }
}

extension GameState {
    func plotZoneSpot(_ plot: Plot, of ref: AssetRef, kind: BuildingKind?) -> (area: CityArea, block: Int?, lot: Int?) {
        if let id = cityPlaceID(of: ref) {
            let parts = id.split(separator: ".")
            if parts.count == 6, let area = Int(parts[3]).flatMap(CityArea.init(rawValue:)) { return (area, Int(parts[4]), Int(parts[5])) }
        }
        return (Self.area(district: plot.district, kind: intendedKind(ofPlot: ref) ?? kind), nil, nil)
    }

    func zoneRefusal(_ kind: BuildingKind, plot: Plot, of ref: AssetRef, floors: Int) -> String? {
        guard plot.zoned == true else { return nil }
        let area = plotZoneSpot(plot, of: ref, kind: kind).area
        return BuildRules.zoneRefusal(kind, area: area, sizeM2: plot.sizeM2, country: plot.country, city: plot.city)
            ?? CityZones.flatsRefusal(kind, floors: floors, area: area, country: plot.country, city: plot.city)
    }

    func permitWeeks(_ planned: Int, city: String, country: String) -> Int {
        planned > 1 ? max(1, planned - areaPermitWeeksSaved(cityID: city, countryCode: country)) : planned
    }

    func flatsRefusal(_ kind: BuildingKind, plot: Plot, of ref: AssetRef, floors: Int) -> String? {
        CityZones.flatsRefusal(kind, floors: floors, area: plotZoneSpot(plot, of: ref, kind: kind).area, country: plot.country, city: plot.city)
    }

    func floorRange(_ kind: BuildingKind, plot: Plot, of ref: AssetRef, tuning: PropertyTuning) -> ClosedRange<Int> {
        let spot = plotZoneSpot(plot, of: ref, kind: kind)
        let district: [String: CityArea] = ["Centre": .centre, "Old Town": .oldTown, "Riverside": .riverside]
        let area = cityPlaceID(of: ref) != nil ? spot.area : district[plot.district] ?? .suburbs
        let city = CityTuning.bundled
        let style = buildStyle(plotID: plot.id).flatMap { city.style($0, country: plot.country) }
        let zoned = plot.zoned == true ? CityZones.maxFloors(spot.area, block: spot.block, lot: spot.lot, country: plot.country, city: plot.city) : nil
        let range = tuning.spec(for: kind).floorRange(caps: city.floorCap(country: plot.country, area: area), style?.floorsMax, zoned)
        let category = CityZones.category(kind)
        guard plot.zoned == true, category == "house" || category == "flats" else { return range }
        return min(max(range.lowerBound, CityZones.zone(spot.area).flatsFrom), range.upperBound)...range.upperBound
    }

    public func buildStyle(plotID: Int) -> String? { rest[StateKey.buildStyles]?[String(plotID)].string }

    public mutating func shortenRunningPermits(tuning: PropertyTuning = .bundled) {
        var records = buildProjects
        var changed = false
        for i in records.indices {
            let project = records[i].project
            guard project.permitWeeksLeft > 0,
                  let rule = ConstructionPlanner.permitRule(kind: project.kind, scope: project.scope, tuning: tuning) else { continue }
            let weeks = ConstructionPlanner.permitWeeks(rule: rule, country: project.plot.country, tuning: tuning)
            guard project.permitWeeksLeft > weeks else { continue }
            records[i].project.permitWeeksLeft = weeks
            records[i].project.plan.permitWeeks = weeks
            changed = true
        }
        if changed { buildProjects = records }
    }
}

public extension GameEngine {
    mutating func setBuildStyle(plot ref: AssetRef, style: String?) {
        update { s, _, _ in
            guard let plot = s.plot(ref) else { return }
            var chosen = s.rest[StateKey.buildStyles]?.decoded(as: [String: String].self) ?? [:]
            let area = plot.zoned == true ? s.plotZoneSpot(plot, of: ref, kind: nil).area : .centre
            let choices = CityLayout.styleChoices(country: plot.country, area: area)
            chosen[String(plot.id)] = style.flatMap { choices.contains($0) ? $0 : nil }
            s.rest[StateKey.buildStyles] = chosen.isEmpty ? nil : JSONValue(encoding: chosen)
        }
    }

    func buildStyleChoices(plot ref: AssetRef) -> [CityTuning.Style] {
        guard let plot = state.plot(ref) else { return [] }
        let area = plot.zoned == true ? state.plotZoneSpot(plot, of: ref, kind: nil).area : .centre
        let choices = CityLayout.styleChoices(country: plot.country, area: area)
        return CityTuning.bundled.styles(country: plot.country).filter { choices.contains($0.id) }
    }

    func buildStyle(of ref: AssetRef) -> (country: String, style: String?)? {
        guard let plot = state.plot(ref) ?? state.building(ref)?.plot else { return nil }
        return (plot.country, state.buildStyle(plotID: plot.id))
    }

    func buildProjectProgress(onPlot ref: AssetRef) -> Double? {
        state.plot(ref).flatMap { state.buildProject(onPlot: $0) }?.project.progress
    }
}
