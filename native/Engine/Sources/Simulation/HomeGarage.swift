import Foundation
import GameCore
import Businesses
import Production

public enum CarStyle: String, CaseIterable, Sendable {
    case hatchback, family, estate, van, electric, suv, saloon, sports, supercar, classic, limousine, pickup
}

public struct HomeCar: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var value: Double
    public var style: CarStyle
    public var artItemID: String
    public var homeID: String?
    public var onDrive: Bool

    public init(id: String, title: String, value: Double, style: CarStyle, artItemID: String, homeID: String?, onDrive: Bool) {
        self.id = id
        self.title = title
        self.value = value
        self.style = style
        self.artItemID = artItemID
        self.homeID = homeID
        self.onDrive = onDrive
    }
}

public struct OwnProduction: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var quantity: Int
}

public extension GameEngine {
    static var producedVehicles: [String] { ["car", "van"] }

    private func personalCars() -> [HomeCar] {
        let luxury = luxuryPieces.filter { $0.item.category == "cars" && $0.companyID == 0 }.map { p in
            HomeCar(id: HomeKey.luxury(p.id), title: p.item.name, value: p.value, style: Self.luxuryStyle(p.item), artItemID: p.item.id, homeID: nil, onDrive: false)
        }
        let owned = PlayerInventory.items(state).filter { ($0.kind == "car" || $0.kind == "van") && $0.isFree }.map { i in
            HomeCar(id: "i" + i.id, title: i.title, value: i.value, style: Self.carStyle(i.ref, kind: i.kind), artItemID: i.ref, homeID: nil, onDrive: false)
        }
        return luxury + owned
    }

    static func carStyle(_ model: String, kind: String) -> CarStyle {
        if let item = Luxury.item(model), item.category == "cars" { return luxuryStyle(item) }
        switch model {
        case "car_s": return .hatchback
        case "car_ev": return .electric
        case "car_lux", "taxi_cmf", "taxi_prm": return .saloon
        case "taxi_ev": return .estate
        case "pickup": return .pickup
        default: return kind == "van" ? .van : .family
        }
    }

    static func luxuryStyle(_ item: Luxury.Item) -> CarStyle {
        switch item.id {
        case "c1": return .saloon
        case "c15": return .estate
        case "c13": return .suv
        case "c12": return .limousine
        case "c2", "c4", "c5", "c6", "c7", "c14": return .supercar
        default: return .sports
        }
    }

    func cars() -> [HomeCar] {
        let homes = homes()
        let record = state.homesRecord
        var place: [String: (String, Bool)] = [:]
        for home in homes where !home.isLet {
            guard let setup = record.homes[home.id] else { continue }
            for id in setup.drive.prefix(home.driveSpaces) where place[id] == nil { place[id] = (home.id, true) }
            for id in setup.garage.prefix(home.garageSpaces) where place[id] == nil { place[id] = (home.id, false) }
        }
        return personalCars().map { car in
            var out = car
            if let at = place[car.id] { out.homeID = at.0; out.onDrive = at.1 }
            return out
        }
    }

    func parkedCars(in key: String) -> [HomeCar] { cars().filter { $0.homeID == key } }

    @discardableResult
    mutating func parkCar(_ carID: String, in key: String, onDrive: Bool) -> Result<Void, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        guard !home.isLet else { return .failure(.isLet) }
        guard let car = cars().first(where: { $0.id == carID }) else { return .failure(.notOwned) }
        if let until = lentUntil(carID) { return .failure(.refused("It is lent to a friend's museum until \(until).")) }
        let verdict = HomeParking.verdict(car.style, onDrive ? home.driveBay : home.garageBay)
        guard verdict == .fits else { return .failure(.doesNotFit(HomeParking.message(car.style, verdict, place: onDrive ? "drive" : "garage"))) }
        let others = parkedCars(in: key).filter { $0.id != carID }
        guard others.filter({ $0.onDrive == onDrive }).count < (onDrive ? home.driveSpaces : home.garageSpaces) else { return .failure(.noSpace) }
        let valid = Set(cars().map(\.id))
        update { s, _, _ in
            var record = s.homesRecord
            for (other, var setup) in record.homes {
                setup.drive.removeAll { $0 == carID || !valid.contains($0) }
                setup.garage.removeAll { $0 == carID || !valid.contains($0) }
                record.homes[other] = setup
            }
            var setup = record.homes[key] ?? HomeSetup()
            if onDrive { setup.drive.append(carID) } else { setup.garage.append(carID) }
            record.homes[key] = setup
            s.homesRecord = record
        }
        refreshHomeCollections()
        return .success(())
    }

    @discardableResult
    mutating func unparkCar(_ carID: String) -> Result<Void, HomeRefusal> {
        guard cars().contains(where: { $0.id == carID && $0.homeID != nil }) else { return .failure(.notPossible) }
        update { s, _, _ in
            var record = s.homesRecord
            for (other, var setup) in record.homes {
                setup.drive.removeAll { $0 == carID }
                setup.garage.removeAll { $0 == carID }
                record.homes[other] = setup
            }
            s.homesRecord = record
        }
        return .success(())
    }

    func ownProducedVehicles() -> [OwnProduction] {
        Self.producedVehicles.compactMap { id in
            let n = Int(state.stockHeld(of: GoodID(rawValue: id)).rounded(.down))
            return n > 0 ? OwnProduction(id: id, title: id == "van" ? "Van from your factory" : "Car from your factory", quantity: n) : nil
        }
    }

    @discardableResult
    mutating func takeOwnProducedVehicle(_ good: String) -> Result<String, HomeRefusal> {
        guard Self.producedVehicles.contains(good), ownProducedVehicles().contains(where: { $0.id == good }) else { return .failure(.noStock) }
        var carID = ""
        var full = false
        let market = BuildRules(state: state, data: data).production.good(GoodID(rawValue: good))?.basePrice ?? 0
        update { s, _, _ in
            var trial = s
            let (taken, short) = trial.consumeStock(good: GoodID(rawValue: good), quantity: 1)
            guard short < 0.000001 else { return }
            let cost = max(1, taken.reduce(0) { $0 + $1.quantity * $1.unitCost })
            let base = max(cost, market)
            let id = "own\(s.seed)-\(trial.makeID())"
            let item = InventoryItem(id: id, kind: good, title: good == "van" ? "Your own van" : "Your own car", family: good, ref: good, age: 0, km: 0, seen: 1, cond: 1,
                                     base: base, paid: cost, luxury: false, lock: "", repairDue: 0, repairTo: 0, repairShop: 0)
            guard PlayerInventory.add(&trial, item) else { full = true; return }
            s = trial
            carID = "i" + id
        }
        if full { return .failure(.inventoryFull) }
        return carID.isEmpty ? .failure(.noStock) : .success(carID)
    }
}
