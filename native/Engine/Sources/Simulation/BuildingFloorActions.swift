import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Property

public enum FloorRefusal: Error, Equatable, Sendable {
    case notYours, noFloor, floorTaken, wrongUse, rentOutOfRange, notEnoughCash, companyNotFound, companyElsewhere, notNextDoor, tooTall, worksUnderWay, joined, closedForWorks

    public var message: String {
        switch self {
        case .notYours: return "You do not own this building."
        case .noFloor: return "This floor does not exist."
        case .floorTaken: return "Someone is already on this floor."
        case .wrongUse: return "This floor cannot be used that way."
        case .rentOutOfRange: return "That rent is too far from what the floor is worth."
        case .notEnoughCash: return "You do not have enough money for this."
        case .companyNotFound: return "This business is not running."
        case .companyElsewhere: return "Another business of yours already uses this building."
        case .notNextDoor: return "Only a place next door that you own can be joined."
        case .tooTall: return "The city does not allow a building that tall here."
        case .worksUnderWay: return "Building work is already under way."
        case .joined: return "Separate the two places first."
        case .closedForWorks: return "The floor is closed while the work is done."
        }
    }
}

public enum RebuildStep: Equatable, Sendable {
    case noticed(tenants: Int, weeks: Int)
    case started(weeks: Int)
}

public struct FloorUnitRead: Equatable, Sendable, Identifiable {
    public var level: Int
    public var part: Int
    public var squareMetres: Int
    public var use: FloorUse
    public var allowedUses: [FloorUse]
    public var holder: FloorHolder?
    public var fairRent: Int
    public var rentRange: ClosedRange<Int>
    public var monthlyIncome: Double
    public var companyName: String?
    public var emptyWeeks: Int?
    public var noticeWeeks: Int?
    public var upkeep = 0
    public var movingWeeks: Int? = nil

    public var id: String { "\(level).\(part)" }
}

public struct RebuildOption: Equatable, Sendable, Identifiable {
    public var floors: Int
    public var cost: Int
    public var materials: [GoodID: Int]
    public var weeks: Int

    public var id: Int { floors }
}

public struct JoinOption: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var address: String
    public var fee: Int
    public var streetM2 = 0
    public var streetRent = 0
    public var streetShops = 1

    public var id: String { placeID }
}

public struct BuildingFloorsRead: Equatable, Sendable {
    public var placeID: String
    public var ref: AssetRef
    public var address: String
    public var country: String
    public var floors: Int
    public var floorM2: Int
    public var units: [FloorUnitRead]
    public var divided: [Int]
    public var joined: JoinOption?
    public var works: FloorWorks?
    public var weeksLeft: Int
    public var rebuild: [RebuildOption]
    public var neighbours: [JoinOption]
    public var divideFee: Int
    public var closedWeeks = 0

    public var monthlyIncome: Double { units.reduce(0) { $0 + $1.monthlyIncome } }
}

struct FloorSite {
    var record: HoldingRecord
    var profile: CityProfile
    var place: CityPlace
    var other: CityPlace?
    var plan: FloorPlan

    var floors: Int { max(plan.floors ?? record.detail[BuiltDetail.floors]?.int ?? place.floors, 1) }
    var ownM2: Int {
        let base = place.floorM2 > 0 ? place.floorM2 : Int((record.detail[BuiltDetail.plot]?.decoded(as: Plot.self)?.sizeM2 ?? Double(place.landM2)) * 0.8) * max(place.floors, 1)
        return base / max(place.floors, 1) * floors
    }
    var top: Int { max(floors, other?.floors ?? 0) }
    var totalM2: Int { ownM2 + (other?.floorM2 ?? 0) }
    var baseRent: Int { place.baseRent + (other?.baseRent ?? 0) }

    func squareMetres(level: Int, part: Int) -> Int? {
        let halves = plan.divided.contains(level) ? 2 : 1
        guard level >= 0, level < top, part >= 0, part < halves else { return nil }
        let joinedM2 = other.map { FloorRules.share(floorM2: $0.floorM2, floors: $0.floors, level: level) } ?? 0
        let total = FloorRules.share(floorM2: ownM2, floors: floors, level: level) + joinedM2
        return total > 0 ? total / halves : nil
    }

    func fair(level: Int, part: Int) -> Int {
        FloorRules.fairRent(baseRent: baseRent, m2: squareMetres(level: level, part: part) ?? 0, totalM2: totalM2, level: level, floors: top, divided: plan.divided.contains(level))
    }

    func closedWeeks(level: Int, week: Int) -> Int {
        level == 0 ? max(0, (plan.closedUntil ?? week) - week) : 0
    }

    func stored(level: Int, part: Int) -> StoredFloor {
        plan.units.first { $0.level == level && $0.part == part } ?? StoredFloor(level: level, part: part, use: FloorUse.standard(level: level, floors: top))
    }
}

extension GameState {
    public var floorPlans: [String: FloorPlan] {
        rest[StateKey.buildingFloors]?.decoded(as: [String: FloorPlan].self) ?? [:]
    }

    mutating func setFloorPlan(_ placeID: String, _ plan: FloorPlan) {
        var all = floorPlans
        all[placeID] = plan.isEmpty ? nil : plan
        rest[StateKey.buildingFloors] = all.isEmpty ? nil : JSONValue(encoding: all)
    }

    public func floorsHeld(_ ref: AssetRef) -> Bool {
        guard let id = cityPlaceID(of: ref) else { return false }
        return floorPlans.contains { (entry: (key: String, value: FloorPlan)) -> Bool in (entry.key == id && entry.value.held) || entry.value.joined == id }
    }

    func floorSite(_ placeID: String, data: GameData) -> FloorSite? {
        guard let record = cityRecord(placeID: placeID), record.ref.kind == .building, record.owner == playerOwner,
              let profile = cityProfile(of: record, data: data), let place = CityLayout.place(id: placeID, city: profile) else { return nil }
        let plan = floorPlans[placeID] ?? FloorPlan()
        let other = plan.joined.flatMap { CityLayout.place(id: $0, city: profile) }
        let site = FloorSite(record: record, profile: profile, place: place, other: other, plan: plan)
        return site.ownM2 > 0 ? site : nil
    }
}

extension FloorSite {
    var cap: Int {
        let tuning = CityTuning.bundled
        var most = tuning.floorCap(country: profile.countryCode, area: place.area) ?? floors
        if let style = tuning.style(place.style, country: profile.countryCode)?.floorsMax { most = min(most, style) }
        if let zoned = CityZones.maxFloors(place.area, block: place.block, lot: place.lot, country: profile.countryCode, city: profile.cityID) { most = min(most, zoned) }
        return most
    }

    var buildingKind: BuildingKind {
        if let built = record.detail[BuiltDetail.kind].flatMap({ BuildingKind(rawValue: $0.string) }) { return built }
        switch place.kind {
        case .office: return .office
        case .warehouse: return .warehouse
        case .house: return .apartments
        case .farm: return .farm
        case .shopBuilding, .emptyPlot, .forest: return .shop
        }
    }

    var rebuildOptions: [RebuildOption] {
        guard plan.joined == nil, plan.works == nil, cap > floors else { return [] }
        return (floors + 1 ... cap).map { (n: Int) -> RebuildOption in
            let materials = ConstructionPlanner.plan(kind: buildingKind, scope: .newBuilding(floors: n), luxury: 1, country: profile.countryCode).materials
            return RebuildOption(floors: n, cost: FloorRules.rebuildCost(basePrice: place.basePrice, floors: floors, to: n), materials: materials, weeks: FloorRules.buildWeeks(floors: n))
        }
    }
}

public extension GameEngine {
    func buildingFloors(placeID: String) -> BuildingFloorsRead? {
        guard let site = state.floorSite(placeID, data: data) else { return nil }
        var units: [FloorUnitRead] = []
        for level in 0 ..< site.top {
            for part in 0 ..< (site.plan.divided.contains(level) ? 2 : 1) {
                guard let m2 = site.squareMetres(level: level, part: part) else { continue }
                let stored = site.stored(level: level, part: part)
                let fair = site.fair(level: level, part: part)
                var income = 0.0
                var name: String?
                switch stored.holder {
                case .town(let rent): income = rent * stored.occupancy
                case .player(let rent): income = rent
                case .company(let id, let rent):
                    income = rent
                    name = state.company(id)?.name
                case nil: break
                }
                let moving: Int? = stored.movedWeek.map { $0 - state.week }.flatMap { $0 > 0 ? $0 : nil }
                units.append(FloorUnitRead(level: level, part: part, squareMetres: m2, use: stored.use, allowedUses: FloorUse.allowed(level: level), holder: stored.holder,
                                           fairRent: fair, rentRange: FloorRules.rentRange(fair: fair), monthlyIncome: income, companyName: name,
                                           emptyWeeks: stored.holder == nil ? stored.emptyWeek.map { max(0, state.week - $0) } : nil,
                                           noticeWeeks: stored.noticeWeek.map { max(0, $0 - state.week) },
                                           upkeep: stored.holder == nil ? FloorRules.emptyUpkeep(fair: fair) : 0, movingWeeks: moving))
            }
        }
        let fee: (CityPlace) -> Int = { (o: CityPlace) -> Int in (site.place.basePrice + o.basePrice) * FloorRules.joinPercent / 100 }
        let taken = Set(state.floorPlans.values.compactMap(\.joined))
        var neighbours: [JoinOption] = []
        if site.plan.joined == nil, !taken.contains(placeID) {
            for record in state.holdings.held(by: state.playerOwner, kind: .building) {
                guard let id = record.detail[BuildingDetail.cityPlace]?.string, id != placeID, !taken.contains(id), state.floorPlans[id]?.joined == nil,
                      let o = CityLayout.place(id: id, city: site.profile), o.area == site.place.area, o.block == site.place.block, abs(o.lot - site.place.lot) == 1, o.floorM2 > 0 else { continue }
                var plan = site.plan
                plan.joined = id
                let joined = FloorSite(record: site.record, profile: site.profile, place: site.place, other: o, plan: plan)
                let parts = plan.divided.contains(0) ? 2 : 1
                neighbours.append(JoinOption(placeID: id, address: o.address, fee: fee(o),
                                             streetM2: (0 ..< parts).reduce(0) { $0 + (joined.squareMetres(level: 0, part: $1) ?? 0) },
                                             streetRent: (0 ..< parts).reduce(0) { $0 + joined.fair(level: 0, part: $1) },
                                             streetShops: parts))
            }
        }
        return BuildingFloorsRead(placeID: placeID, ref: site.record.ref, address: site.place.address, country: site.profile.countryCode, floors: site.floors, floorM2: site.totalM2,
                                  units: units, divided: site.plan.divided, joined: site.other.map { JoinOption(placeID: $0.id, address: $0.address, fee: 0) },
                                  works: site.plan.works, weeksLeft: max(0, (site.plan.works?.readyWeek ?? state.week) - state.week), rebuild: site.rebuildOptions,
                                  neighbours: neighbours.sorted { $0.placeID < $1.placeID }, divideFee: site.place.basePrice * FloorRules.dividePercent / 100,
                                  closedWeeks: site.closedWeeks(level: 0, week: state.week))
    }

    @discardableResult
    mutating func setFloorUse(placeID: String, level: Int, part: Int = 0, use: FloorUse) -> Result<Void, FloorRefusal> {
        editFloor(placeID: placeID, level: level, part: part) { (_: FloorSite, unit: inout StoredFloor) -> FloorRefusal? in
            if unit.holder != nil { return .floorTaken }
            guard FloorUse.allowed(level: level).contains(use) else { return .wrongUse }
            unit.use = use
            return nil
        }
    }

    @discardableResult
    mutating func letFloorToTown(placeID: String, level: Int, part: Int = 0, rent: Double) -> Result<Void, FloorRefusal> {
        if state.floorSite(placeID, data: data).map({ $0.closedWeeks(level: level, week: state.week) > 0 }) == true { return .failure(.closedForWorks) }
        stopWholeTownRent(placeID: placeID)
        return editFloor(placeID: placeID, level: level, part: part) { (site: FloorSite, unit: inout StoredFloor) -> FloorRefusal? in
            if let holder = unit.holder, case .town = holder {} else if unit.holder != nil { return .floorTaken }
            guard FloorRules.rentRange(fair: site.fair(level: level, part: part)).contains(Int(saturating: rent.rounded())) else { return .rentOutOfRange }
            unit.holder = .town(rent: rent.rounded())
            unit.emptyWeek = nil
            unit.noticeWeek = nil
            return nil
        }
    }

    @discardableResult
    mutating func setFloorTenant(placeID: String, level: Int, part: Int = 0, playerRent: Double?) -> Result<Void, FloorRefusal> {
        editFloor(placeID: placeID, level: level, part: part) { (_: FloorSite, unit: inout StoredFloor) -> FloorRefusal? in
            if let playerRent {
                unit.holder = .player(rent: playerRent)
            } else if case .player = unit.holder {
                unit.holder = nil
                unit.occupancy = 0
            }
            return nil
        }
    }

    @discardableResult
    mutating func clearFloor(placeID: String, level: Int, part: Int = 0) -> Result<Void, FloorRefusal> {
        let week = state.week
        return editFloor(placeID: placeID, level: level, part: part) { (_: FloorSite, unit: inout StoredFloor) -> FloorRefusal? in
            if case .player = unit.holder { return .floorTaken }
            if unit.holder != nil { unit.emptyWeek = week }
            unit.holder = nil
            unit.occupancy = 0
            unit.noticeWeek = nil
            return nil
        }
    }

    @discardableResult
    mutating func giveFloorNotice(placeID: String, level: Int, part: Int = 0) -> Result<Void, FloorRefusal> {
        let week = state.week
        return editFloor(placeID: placeID, level: level, part: part) { (_: FloorSite, unit: inout StoredFloor) -> FloorRefusal? in
            guard case .town = unit.holder else { return .floorTaken }
            if unit.noticeWeek == nil { unit.noticeWeek = week + FloorRules.noticeWeeks }
            return nil
        }
    }

    @discardableResult
    mutating func moveCompanyToFloor(placeID: String, level: Int, part: Int = 0, companyID: Int) -> Result<Void, FloorRefusal> {
        guard let site = state.floorSite(placeID, data: data) else { return .failure(.notYours) }
        guard let company = state.company(companyID), company.status.isLive else { return .failure(.companyNotFound) }
        if let used = site.record.usedBy, used != companyID { return .failure(.companyElsewhere) }
        guard site.squareMetres(level: level, part: part) != nil else { return .failure(.noFloor) }
        guard site.stored(level: level, part: part).holder == nil else { return .failure(.floorTaken) }
        guard site.closedWeeks(level: level, week: state.week) == 0 else { return .failure(.closedForWorks) }
        stopWholeTownRent(placeID: placeID)
        if site.record.usedBy == nil {
            let old = state.premises(ofBusiness: companyID)
            if old.hasPlace && !old.owned {
                update { s, _, _ in
                    CompanySetup.returnDeposit(&s, companyID: companyID)
                    s.releasePremises(ofBusiness: companyID)
                }
            }
            if state.building(site.record.ref) != nil {
                if case .failure(let why) = assignBusiness(building: site.record.ref, businessID: companyID) {
                    return .failure(why == .notEnoughCash ? .notEnoughCash : .companyNotFound)
                }
            } else {
                update { s, _, _ in
                    s.useBuilding(site.record.ref, forBusiness: companyID)
                    s.ensureMainLocation(ofBusiness: companyID)
                }
            }
        }
        let rent = Double(site.fair(level: level, part: part) * FloorRules.companyPercent / 100)
        let moved: Int = state.week + FloorRules.moveWeeks
        return editFloor(placeID: placeID, level: level, part: part) { (_: FloorSite, unit: inout StoredFloor) -> FloorRefusal? in
            unit.holder = .company(id: companyID, rent: rent)
            unit.emptyWeek = nil
            unit.movedWeek = moved
            return nil
        }
    }

    @discardableResult
    mutating func divideFloor(placeID: String, level: Int, divided: Bool, charged: Bool = true) -> Result<Void, FloorRefusal> {
        guard let site = state.floorSite(placeID, data: data) else { return .failure(.notYours) }
        guard level >= 0, level < site.top else { return .failure(.noFloor) }
        guard !site.plan.units.contains(where: { $0.level == level && $0.holder != nil }) else { return .failure(.floorTaken) }
        guard site.plan.divided.contains(level) != divided else { return .success(()) }
        let fee = Double(site.place.basePrice * FloorRules.dividePercent / 100)
        guard !charged || state.cash >= fee else { return .failure(.notEnoughCash) }
        update { s, _, _ in
            if charged { Payments.playerPays(&s, fee, label: "Building work") }
            if let ref = s.cityRecord(placeID: placeID)?.ref { s.addBuildingSpend(ref, fee) }
            var plan = site.plan
            plan.units.removeAll { $0.level == level }
            plan.divided = divided ? (plan.divided + [level]).sorted() : plan.divided.filter { $0 != level }
            if level == 0 { plan.closedUntil = s.week + FloorRules.dividingWeeks }
            s.setFloorPlan(placeID, plan)
        }
        return .success(())
    }

    @discardableResult
    mutating func joinPlaces(placeID: String, with other: String, charged: Bool = true) -> Result<Void, FloorRefusal> {
        guard let read = buildingFloors(placeID: placeID), let option = read.neighbours.first(where: { $0.placeID == other }),
              let site = state.floorSite(placeID, data: data), let next = state.floorSite(other, data: data) else { return .failure(.notNextDoor) }
        guard !site.plan.held, !next.plan.held else { return .failure(.floorTaken) }
        guard site.plan.works == nil, next.plan.works == nil else { return .failure(.worksUnderWay) }
        guard !charged || state.cash >= Double(option.fee) else { return .failure(.notEnoughCash) }
        stopWholeTownRent(placeID: placeID)
        stopWholeTownRent(placeID: other)
        update { s, _, _ in
            if charged { Payments.playerPays(&s, Double(option.fee), label: "Building work") }
            if let ref = s.cityRecord(placeID: placeID)?.ref { s.addBuildingSpend(ref, Double(option.fee)) }
            var plan = site.plan
            plan.joined = other
            plan.units = []
            s.setFloorPlan(placeID, plan)
        }
        return .success(())
    }

    mutating func separatePlaces(placeID: String) -> Result<Void, FloorRefusal> {
        guard let site = state.floorSite(placeID, data: data) else { return .failure(.notYours) }
        guard !site.plan.held else { return .failure(.floorTaken) }
        update { s, _, _ in
            var plan = site.plan
            plan.joined = nil
            plan.units = []
            s.setFloorPlan(placeID, plan)
        }
        return .success(())
    }

    func rebuildRefusal(placeID: String, floors: Int) -> FloorRefusal? {
        guard let site = state.floorSite(placeID, data: data) else { return .notYours }
        guard site.plan.joined == nil else { return .joined }
        guard site.plan.works == nil else { return .worksUnderWay }
        guard site.rebuildOptions.contains(where: { $0.floors == floors }) else { return .tooTall }
        guard !site.plan.units.contains(where: { if case .player = $0.holder { return true } else { return false } }) else { return .floorTaken }
        return nil
    }

    @discardableResult
    mutating func rebuildBigger(placeID: String, floors: Int, charged: Bool = true) -> Result<RebuildStep, FloorRefusal> {
        if let why = rebuildRefusal(placeID: placeID, floors: floors) { return .failure(why) }
        guard let site = state.floorSite(placeID, data: data), let option = site.rebuildOptions.first(where: { $0.floors == floors }) else { return .failure(.notYours) }
        let tenants = site.plan.units.filter { if case .town = $0.holder { return true } else { return false } }
        if !tenants.isEmpty {
            for unit in tenants { giveFloorNotice(placeID: placeID, level: unit.level, part: unit.part) }
            let weeks = buildingFloors(placeID: placeID)?.units.compactMap(\.noticeWeeks).max() ?? FloorRules.noticeWeeks
            return .success(.noticed(tenants: tenants.count, weeks: weeks))
        }
        guard !charged || state.cash >= Double(option.cost) else { return .failure(.notEnoughCash) }
        stopWholeTownRent(placeID: placeID)
        update { s, _, _ in
            if charged { Payments.playerPays(&s, Double(option.cost), label: "Rebuilding") }
            if let ref = s.cityRecord(placeID: placeID)?.ref { s.addBuildingSpend(ref, Double(option.cost)) }
            var plan = site.plan
            plan.works = FloorWorks(floors: floors, readyWeek: s.week + option.weeks, cost: Double(option.cost))
            s.setFloorPlan(placeID, plan)
        }
        return .success(.started(weeks: option.weeks))
    }

    mutating func followSharedRebuild(placeID: String, floors: Int, readyWeek: Int, cost: Int) -> Bool {
        guard let site = state.floorSite(placeID, data: data) else { return false }
        if site.floors >= floors { return true }
        if site.plan.works == nil {
            stopWholeTownRent(placeID: placeID)
            update { s, _, _ in
                if let ref = s.cityRecord(placeID: placeID)?.ref { s.addBuildingSpend(ref, Double(cost)) }
                var plan = s.floorPlans[placeID] ?? FloorPlan()
                plan.works = FloorWorks(floors: floors, readyWeek: readyWeek, cost: Double(cost))
                s.setFloorPlan(placeID, plan)
            }
        }
        guard state.floorSite(placeID, data: data)?.plan.works?.floors == floors, state.week >= readyWeek else { return false }
        finishRebuild(placeID: placeID, floors: floors)
        return true
    }

    mutating func finishRebuild(placeID: String, floors: Int) {
        update { s, d, _ in BuildingFloorWeek.finish(&s, placeID: placeID, floors: floors, data: d) }
    }

    private mutating func stopWholeTownRent(placeID: String) {
        guard let site = state.floorSite(placeID, data: data), let building = state.building(site.record.ref), case .rentedToTown = building.use else { return }
        stopTownRent(building: site.record.ref)
    }

    private mutating func editFloor(placeID: String, level: Int, part: Int, _ change: (FloorSite, inout StoredFloor) -> FloorRefusal?) -> Result<Void, FloorRefusal> {
        guard let site = state.floorSite(placeID, data: data) else { return .failure(.notYours) }
        guard site.squareMetres(level: level, part: part) != nil else { return .failure(.noFloor) }
        guard site.plan.works == nil else { return .failure(.worksUnderWay) }
        var unit = site.stored(level: level, part: part)
        if let why = change(site, &unit) { return .failure(why) }
        update { s, _, _ in
            var plan = site.plan
            plan.units.removeAll { $0.level == level && $0.part == part }
            plan.units.append(unit)
            plan.units.sort { ($0.level, $0.part) < ($1.level, $1.part) }
            s.setFloorPlan(placeID, plan)
        }
        return .success(())
    }
}

enum BuildingFloorWeek {
    static func weekly(_ s: inout GameState, data: GameData) {
        for (placeID, saved) in s.floorPlans.sorted(by: { $0.key < $1.key }) {
            guard s.cityRecord(placeID: placeID)?.owner == s.playerOwner else {
                s.setFloorPlan(placeID, FloorPlan())
                continue
            }
            if let works = saved.works, s.week >= works.readyWeek {
                finish(&s, placeID: placeID, floors: works.floors, data: data)
            }
            guard let site = s.floorSite(placeID, data: data) else { continue }
            var plan = site.plan
            if let until = plan.closedUntil, s.week >= until { plan.closedUntil = nil }
            for i in plan.units.indices {
                if let due = plan.units[i].noticeWeek, s.week >= due {
                    plan.units[i].holder = nil
                    plan.units[i].noticeWeek = nil
                    plan.units[i].occupancy = 0
                    plan.units[i].emptyWeek = s.week
                }
                switch plan.units[i].holder {
                case .town(let rent):
                    let target = FloorRules.occupancyTarget(rent: rent, fair: Double(site.fair(level: plan.units[i].level, part: plan.units[i].part)))
                    plan.units[i].occupancy += max(-0.25, min(0.25, target - plan.units[i].occupancy))
                case .company(let id, _):
                    if s.company(id)?.status.isLive != true { plan.units[i].holder = nil }
                case .player, nil: break
                }
            }
            s.setFloorPlan(placeID, plan)
        }
    }

    static func upkeep(_ s: GameState, placeID: String, data: GameData) -> Int {
        guard let site = s.floorSite(placeID, data: data), site.plan.held, site.plan.works == nil else { return 0 }
        var total = 0
        for level in 0 ..< site.top {
            for part in 0 ..< (site.plan.divided.contains(level) ? 2 : 1) where site.squareMetres(level: level, part: part) != nil && site.stored(level: level, part: part).holder == nil {
                total += FloorRules.emptyUpkeep(fair: site.fair(level: level, part: part))
            }
        }
        return total
    }

    static func monthly(_ s: inout GameState, data: GameData? = nil) {
        for (placeID, plan) in s.floorPlans.sorted(by: { $0.key < $1.key }) {
            if let data {
                let due = upkeep(s, placeID: placeID, data: data)
                if due > 0 { Payments.playerPays(&s, Double(due), label: "Upkeep of empty floors") }
            }
            for unit in plan.units {
                switch unit.holder {
                case .town(let rent):
                    let amount = rent * unit.occupancy
                    if amount > 0 { Payments.playerReceives(&s, amount, label: "Floor rent from tenants") }
                case .company(let id, let rent):
                    guard (unit.movedWeek ?? 0) <= s.week else { break }
                    Payments.companyPays(&s, companyID: id, amount: rent, category: "rent", label: "Rent to you")
                    Payments.playerReceives(&s, rent, label: "Floor rent from your business", companyID: id)
                case .player, nil: break
                }
            }
        }
    }

    static func finish(_ s: inout GameState, placeID: String, floors: Int, data: GameData) {
        guard let site = s.floorSite(placeID, data: data) else { return }
        guard floors >= site.floors else { return }
        var plan = site.plan
        if let works = plan.works, works.floors <= floors { plan.works = nil }
        plan.floors = floors
        s.setFloorPlan(placeID, plan)
        if var building = s.building(site.record.ref) {
            building.floors = floors
            s.writeBuilding(building, value: s.buildingValue(site.record.ref))
        }
    }
}
