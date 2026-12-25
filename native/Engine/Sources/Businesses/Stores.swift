import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum Stores {
    public enum Status: Equatable, Sendable {
        case trading
        case fittingOut(weeksLeft: Int)
        case noStaff(role: String)
        case noEquipment(name: String)
    }

    public enum FitOutPace: String, CaseIterable, Sendable {
        case standard, quick
        public var costFactor: Double { self == .quick ? 1.35 : 1 }
        var weekFactor: Double { self == .quick ? 0.6 : 1 }
    }

    static let storeKey = "st"

    struct Store {
        var record: HoldingRecord
        var status: Status
        var size: Double
        var space: Double
        var staffed: Double
        var equipped: Double
        var steps = Steps(rooms: true, team: true, equipment: true, role: nil, kit: [])
        var ready: Int { steps.ready }
    }

    public static let readySteps = 3

    public struct Steps: Equatable, Sendable {
        public var rooms: Bool
        public var team: Bool
        public var equipment: Bool
        public var role: String?
        public var kit: [String]
        public var ready: Int { (rooms ? 1 : 0) + (team ? 1 : 0) + (equipment ? 1 : 0) }
    }

    struct Plan {
        var stores: [Store] = []
        var staffIDs: Set<Int> = []
        var equipment: [String: Int] = [:]
    }

    static let sameCityOverlap = 0.7
    static let reachExponent = 0.7
    static let largestSize = 3.0
    static let smallestSize = 0.3
    static let uncoveredSupportRole = 0.6
    static let unknownAtOpening = 0.2
    static let weeksToBeKnown = 52.0
    static let crowdWorthFollowing = 1.15
    static let townSizeExponent = 0.4
    static let supportRoundsDownBy = 0.25

    static func homes(_ s: GameState, businessID: Int) -> [HoldingRecord] {
        s.locationRecords(ofBusiness: businessID).filter { $0.detail[BuildingDetail.fitReady] == nil }
    }

    static func branches(_ s: GameState, businessID: Int) -> [HoldingRecord] {
        s.locationRecords(ofBusiness: businessID).filter { $0.detail[BuildingDetail.fitReady] != nil }
            .sorted { (readyWeek($0), $0.ref.id) < (readyWeek($1), $1.ref.id) }
    }

    static func readyWeek(_ r: HoldingRecord) -> Int { r.detail[BuildingDetail.fitReady]?.int ?? 0 }
    static func isMove(_ r: HoldingRecord) -> Bool { r.detail[BuildingDetail.movingIn]?.bool == true }

    public static func isMoving(_ s: GameState, businessID: Int) -> Bool { branches(s, businessID: businessID).contains(where: isMove) }

    public static func homeSquareMetres(_ s: GameState, businessID: Int) -> Double {
        homes(s, businessID: businessID).reduce(0) { $0 + s.premises(of: $1).squareMetres }
    }

    public static func fitOutWeeks(kind: String, squareMetres: Double, pace: FitOutPace = .standard) -> Int {
        let base = ["office": 2, "shop": 3, "warehouse": 2, "yard": 1, "industrial": 4, "kitchen": 5, "clinic": 5, "gym": 6, "hotel": 10][kind] ?? 3
        let weeks = min(16, base + Int(saturating: (squareMetres / 200).rounded(.down)))
        return max(1, Int(saturating: (Double(weeks) * pace.weekFactor).rounded(.up)))
    }

    static func size(squareMetres: Double, _ bd: Trade) -> Double {
        bd.premisesM2 > 0 ? clamp(squareMetres / bd.premisesM2, smallestSize, largestSize) : 1
    }

    static func staffNeed(_ bd: Trade, size: Double) -> [(role: String, count: Int)] {
        bd.standardStaff.enumerated().map { i, spec in
            let n = Int(jsRound((spec.count + (i == 0 ? bd.ownerFTE : 0)) * size))
            return (role: spec.role, count: i == 0 ? max(1, n) : max(0, Int(jsRound(spec.count * size - supportRoundsDownBy))))
        }
    }

    static func countedEquipment(_ bd: Trade) -> [EquipmentSpec] { bd.equipment.filter { $0.opensTheTrade && $0.vehicleModels == nil } }

    static func equipmentNeed(_ e: EquipmentSpec, size: Double) -> Int {
        e.standardCount > 0 ? Int(max(1, jsRound(e.standardCount * size))) : (e.isRequired ? 1 : 0)
    }

    static func plan(_ co: Company, _ bd: Trade, _ w: World) -> Plan {
        var out = Plan()
        let branches = branches(w.state, businessID: co.id)
        guard !branches.isEmpty else { return out }
        let needsStaff = !bd.hasTrait("noStaff")
        let everyone = w.state.staff(of: co).sorted { $0.id < $1.id }
        let pinned = Set(branches.map(\.ref.id))
        let staff = everyone.filter { !pinned.contains($0.value(storeKey).int) }
        var spareStaff: [String: [StaffMember]] = [:]
        let kept = branches.lazy.compactMap { $0.detail[BuildingDetail.homeTeam] }.first { !$0.isNull }
        for (i, spec) in bd.standardStaff.enumerated() {
            let atHome = kept.map { Int($0[spec.role].double) } ?? Int(max(i == 0 ? 1 : 0, jsRound(spec.count * co.size)))
            spareStaff[spec.role] = Array(staff.filter { $0.role == spec.role }.dropFirst(atHome))
        }
        var spareEquipment: [String: Int] = [:]
        for e in countedEquipment(bd) {
            let installed = Int(CapacityModel.equipmentCount(w.state, co, e))
            spareEquipment[e.id] = max(0, installed - equipmentNeed(e, size: co.size))
        }
        for record in branches {
            let m2 = w.state.premises(of: record).squareMetres
            let size = size(squareMetres: m2, bd)
            let space = bd.premisesM2 > 0 ? min(largestSize, m2 / bd.premisesM2) : size
            var store = Store(record: record, status: .trading, size: size, space: space, staffed: size, equipped: size)
            let left = readyWeek(record) - w.state.week
            let lead = needsStaff ? staffNeed(bd, size: size).first : nil
            let hasTeam: Bool = lead.map { need in
                need.count == 0 || !(spareStaff[need.role] ?? []).isEmpty || everyone.contains { $0.role == need.role && $0.value(storeKey).int == record.ref.id }
            } ?? true
            let hasKit: Bool = countedEquipment(bd).allSatisfy { !$0.isRequired || equipmentNeed($0, size: size) == 0 || (spareEquipment[$0.id] ?? 0) > 0 }
            store.steps = Steps(rooms: !(isMove(record) || left > 0), team: hasTeam, equipment: hasKit,
                                role: lead.map { w.catalog.tables.roles[$0.role]?.name ?? $0.role },
                                kit: countedEquipment(bd).filter { $0.isRequired && equipmentNeed($0, size: size) > 0 }.map(\.name))
            if isMove(record) || left > 0 {
                store.status = .fittingOut(weeksLeft: max(0, left))
                out.stores.append(store)
                continue
            }
            var taken: [StaffMember] = []
            var support = 1.0
            var core = 1.0
            if needsStaff {
                for (i, need) in staffNeed(bd, size: size).enumerated() where need.count > 0 {
                    let moved = everyone.filter { $0.role == need.role && $0.value(storeKey).int == record.ref.id }
                    let pool = moved + (spareStaff[need.role] ?? [])
                    let got = Array(pool.prefix(need.count))
                    let fte = StaffModel.fullTimeEquivalents(role: need.role, staff: got, people: w.state.people, week: w.week, salesRoles: w.catalog.tables.salesRoles)
                    let share = fte / (Double(need.count) * 0.92)
                    if i == 0 {
                        if got.isEmpty { store.status = .noStaff(role: w.catalog.tables.roles[need.role]?.name ?? need.role) }
                        core = share
                    } else {
                        support = min(support, got.isEmpty ? uncoveredSupportRole : min(1, share))
                    }
                    taken += got
                }
            }
            var units: [String: Int] = [:]
            var equipment = 1.0
            for e in countedEquipment(bd) {
                let need = equipmentNeed(e, size: size)
                if need == 0 { continue }
                let got = min(need, spareEquipment[e.id] ?? 0)
                units[e.id] = got
                if got == 0 && e.isRequired { store.status = .noEquipment(name: e.name) }
                if e.limitsCapacity && e.standardCount > 0 {
                    equipment = min(equipment, Double(got) / Double(need) * (0.7 + 0.3 * CapacityModel.equipmentCondition(w.state, co, e)))
                }
            }
            if store.status == .trading && equipment <= 0 {
                store.status = .noEquipment(name: countedEquipment(bd).first { $0.limitsCapacity && (units[$0.id] ?? 0) == 0 }?.name ?? "Equipment")
            }
            guard store.status == .trading else {
                out.stores.append(store)
                continue
            }
            store.staffed = size * min(core, core * support)
            store.equipped = size * equipment
            for person in taken {
                out.staffIDs.insert(person.id)
                spareStaff[person.role]?.removeAll { $0.id == person.id }
            }
            for (id, n) in units {
                out.equipment[id, default: 0] += n
                spareEquipment[id, default: 0] -= n
            }
            out.stores.append(store)
        }
        return out
    }

    public static func readiness(_ s: GameState, businessID: Int, data: GameData) -> [(building: AssetRef, ready: Int)] {
        guard let co = s.company(businessID), let bd = data.catalog[co.type] else { return [] }
        return plan(co, bd, World(state: s, data: data)).stores.map { (building: $0.record.ref, ready: $0.ready) }
    }

    public static func steps(_ s: GameState, businessID: Int, building: AssetRef, data: GameData) -> Steps? {
        guard let co = s.company(businessID), let bd = data.catalog[co.type] else { return nil }
        return plan(co, bd, World(state: s, data: data)).stores.first { $0.record.ref == building }?.steps
    }

    public static func status(_ s: GameState, businessID: Int, building: AssetRef, data: GameData) -> Status {
        guard let co = s.company(businessID), let bd = data.catalog[co.type] else { return .trading }
        return plan(co, bd, World(state: s, data: data)).stores.first { $0.record.ref == building }?.status ?? .trading
    }

    static func tradingCount(_ co: Company, _ w: World) -> Int {
        let home = max(1, homes(w.state, businessID: co.id).count)
        guard !branches(w.state, businessID: co.id).isEmpty, let bd = w.catalog[co.type] else { return home }
        return home + plan(co, bd, w).stores.filter { $0.status == .trading }.count
    }

    static func unreached(_ co: Company, _ w: World) -> Double {
        guard !branches(w.state, businessID: co.id).isEmpty, let bd = w.catalog[co.type] else { return 0 }
        let trading = zip(plan(co, bd, w).stores, demandFactors(co, bd, w).stores).filter { $0.0.status == .trading }
        return trading.reduce(0) { $0 + 1 - min(1, $1.1) }
    }

    private static func place(_ record: HoldingRecord, _ co: Company, _ w: World) -> (cityID: String, pull: Double) {
        let cityID = w.state.cityID(ofBuilding: record, fallback: co.cityID)
        let country = w.state.countryCode(ofBuilding: record, fallback: co.countryCode)
        let cityDemand = w.countries.city(cityID, preferring: country)?.city.demand ?? 1
        let kind = record.detail[BuildingDetail.placeKind]?.string ?? ""
        let location = record.detail[BuildingDetail.location].flatMap { $0.isNull ? nil : $0.double } ?? 1
        let footTraffic = Competition.isFootTraffic(kind) && location != 0 ? location : 1
        return (cityID, cityDemand * footTraffic)
    }

    static func known(weeksOpen: Int) -> Double {
        unknownAtOpening + (1 - unknownAtOpening) * clamp(Double(weeksOpen) / weeksToBeKnown, 0, 1)
    }

    public static func settling(_ s: GameState, businessID: Int) -> [(building: AssetRef, known: Double)] {
        branches(s, businessID: businessID)
            .filter { !isMove($0) && readyWeek($0) <= s.week }
            .map { (building: $0.ref, known: known(weeksOpen: s.week - readyWeek($0))) }
            .filter { $0.known < 1 }
    }

    private static func people(_ record: HoldingRecord, _ co: Company, _ w: World) -> Double {
        let country = w.state.countryCode(ofBuilding: record, fallback: co.countryCode)
        return max(1, w.countries.city(w.state.cityID(ofBuilding: record, fallback: co.cityID), preferring: country)?.city.population ?? 1)
    }

    private static func rentLevel(_ record: HoldingRecord) -> Double { (record.detail["rf"]?.double ?? 1).squareRoot() }

    static func demandFactors(_ co: Company, _ bd: Trade, _ w: World) -> (home: Double, stores: [Double]) {
        let records = homes(w.state, businessID: co.id)
        var seenInCity: [String: Int] = [:]
        let weights: [Double] = records.map { record in
            let (cityID, pull) = place(record, co, w)
            let earlier = seenInCity[cityID, default: 0]
            seenInCity[cityID] = earlier + 1
            return pull * pow(sameCityOverlap, Double(earlier))
        }
        let home = records.count > 1 && (weights.first ?? 0) > 0 ? weights.reduce(0, +) / weights[0] : 1
        let stores = plan(co, bd, w).stores
        guard !stores.isEmpty, let first = records.first else { return (home, []) }
        let base = place(first, co, w).pull * rentLevel(first)
        let homeTown = people(first, co, w)
        let shares: [Double] = stores.map { store in
            guard store.status == .trading, base > 0 else { return 0 }
            let (cityID, pull) = place(store.record, co, w)
            let earlier = seenInCity[cityID, default: 0]
            seenInCity[cityID] = earlier + 1
            return share(pull: pull, rent: rentLevel(store.record), base: base, town: people(store.record, co, w) / homeTown, size: store.size, company: co, earlier: earlier)
                * known(weeksOpen: w.state.week - readyWeek(store.record))
        }
        return (home, shares)
    }

    private static func share(pull: Double, rent: Double, base: Double, town: Double, size: Double, company co: Company, earlier: Int) -> Double {
        pull * rent / base * clamp(pow(town, townSizeExponent), 0.15, 1.15) * pow(size / max(smallestSize, co.size), reachExponent) * pow(sameCityOverlap, Double(earlier))
    }

    static func prospect(_ record: HoldingRecord, _ co: Company, _ bd: Trade, _ w: World) -> (share: Double, shared: Double) {
        let records = homes(w.state, businessID: co.id)
        guard let first = records.first else { return (1, 0) }
        let base = place(first, co, w).pull * rentLevel(first)
        guard base > 0 else { return (0, 0) }
        let (cityID, pull) = place(record, co, w)
        let earlier = w.state.locationRecords(ofBusiness: co.id).filter { w.state.cityID(ofBuilding: $0, fallback: co.cityID) == cityID }.count
        let size = size(squareMetres: w.state.premises(of: record).squareMetres, bd)
        return (share(pull: pull, rent: rentLevel(record), base: base, town: people(record, co, w) / people(first, co, w), size: size, company: co, earlier: earlier),
                1 - pow(sameCityOverlap, Double(earlier)))
    }

    static func unit(_ co: Company, _ bd: Trade, _ w: World, squareMetres m2: Double) -> Double {
        let size = size(squareMetres: m2, bd)
        let space = bd.premisesM2 > 0 ? min(largestSize, m2 / bd.premisesM2) : size
        let probe = Plan(stores: [Store(record: HoldingRecord(ref: AssetRef(kind: .building, id: 0), owner: w.state.playerOwner, usedBy: co.id, detail: [:]),
                                        status: .trading, size: size, space: space, staffed: size, equipped: size)])
        return capacities(probe, co, bd, w).first ?? 0
    }

    static func capacities(_ plan: Plan, _ co: Company, _ bd: Trade, _ w: World) -> [Double] {
        guard !plan.stores.isEmpty else { return [] }
        var scale = DemandModel.modifier(co, "cap") * Knobs.effect(co, bd, "k", w, sum: false)
        if let t = CapacityModel.hoursPerUnit[bd.id], let first = bd.standardStaff.first {
            let perHead = bd.normalCapacity / (first.count + bd.ownerFTE) / 0.92
            if perHead > 0 { scale *= max(1, 37.5 * t.productiveShare / t.hours / perHead) }
        }
        scale *= Weather.effect(for: co, trade: bd, week: w.week, seed: w.state.seed, tables: w.balance.weather).capacity
        return plan.stores.map { store in
            store.status == .trading ? max(0, bd.normalCapacity / 0.92 * min(store.staffed, store.equipped, store.space) * scale) : 0
        }
    }

    static func servable(_ capacities: [Double], home: Double, _ dm: DemandResult) -> Double {
        let homeShare = max(0, 1 - dm.storeShares.reduce(0, +))
        guard homeShare > 0, dm.storeShares.count == capacities.count else { return 0 }
        let proven = min(homeShare * dm.customers, home * crowdWorthFollowing)
        return zip(dm.storeShares, capacities).reduce(0) { $0 + min($1.0 / homeShare * proven, $1.1) }
    }

    static func overhead(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard !branches(w.state, businessID: co.id).isEmpty else { return 0 }
        return plan(co, bd, w).stores.filter { $0.status == .trading }.reduce(0) { total, store in
            let cityID = w.state.cityID(ofBuilding: store.record, fallback: co.cityID)
            let country = w.state.countryCode(ofBuilding: store.record, fallback: co.countryCode)
            return total + bd.fixedWeekly * pow(store.size, 0.6) * CompanyCosts.overheadIndex(w.countries.city(cityID, preferring: country)?.city)
        }
    }

    static func weekly(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        let id = s.companies[i].id
        for record in branches(s, businessID: id) where readyWeek(record) == s.week || (isMove(record) && readyWeek(record) < s.week) {
            if isMove(record) {
                finishMove(&s, companyID: id, to: record.ref)
                continue
            }
            let title = s.premises(of: record).title
            let name = s.companies[i].name
            switch status(s, businessID: id, building: record.ref, data: data) {
            case .noStaff(let role): s.note("\(title) is fitted out. \(name) sells nothing there until it has a spare \(role.lowercased()).", tone: "bad", companyID: id)
            case .noEquipment(let what): s.note("\(title) is fitted out. \(name) sells nothing there until it has a spare \(what.lowercased()).", tone: "bad", companyID: id)
            default: s.note("\(title) is fitted out and \(name) is open there.", tone: "good", companyID: id)
            }
        }
    }

    static func finishMove(_ s: inout GameState, companyID: Int, to ref: AssetRef) {
        CompanySetup.returnDeposit(&s, companyID: companyID)
        s.releasePremises(ofBusiness: companyID)
        s.setBuildingDetail(ref, BuildingDetail.fitReady, nil)
        s.setBuildingDetail(ref, BuildingDetail.movingIn, nil)
        s.setBuildingDetail(ref, BuildingDetail.main, .bool(true))
        s.refreshFlagship(ofBusiness: companyID)
        s.note("\(s.company(companyID)?.name ?? "The company") has moved into \(s.premises(ofBusiness: companyID).title).", tone: "good", companyID: companyID)
    }
}
