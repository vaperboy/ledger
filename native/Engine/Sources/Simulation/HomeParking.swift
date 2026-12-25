import Foundation
import GameCore
import Countries
import Businesses
import Finance

public struct CarSize: Equatable, Sendable {
    public var length: Double
    public var width: Double
    public var height: Double
}

public struct ParkingBay: Equatable, Sendable {
    public var length: Double
    public var width: Double
    public var door: Double?
}

public enum ParkVerdict: Equatable, Sendable {
    case fits
    case tooLong(car: Double, limit: Double)
    case tooWide(car: Double, limit: Double)
    case tooHigh(car: Double, limit: Double)
    case full
}

public enum GarageLook: String, CaseIterable, Sendable {
    case simple, modern, classic, designer

    public var title: String { rawValue.capitalized }

    public var basePrice: Double {
        switch self {
        case .simple: return 0
        case .modern: return 60_000
        case .classic: return 95_000
        case .designer: return 180_000
        }
    }
}

public extension CarStyle {
    var size: CarSize {
        switch self {
        case .hatchback: return CarSize(length: 4.0, width: 1.8, height: 1.5)
        case .family: return CarSize(length: 4.5, width: 1.8, height: 1.5)
        case .estate: return CarSize(length: 4.8, width: 1.85, height: 1.5)
        case .van: return CarSize(length: 5.4, width: 2.05, height: 2.5)
        case .electric: return CarSize(length: 4.2, width: 1.8, height: 1.55)
        case .suv: return CarSize(length: 4.9, width: 2.0, height: 1.8)
        case .saloon: return CarSize(length: 4.9, width: 1.9, height: 1.47)
        case .sports: return CarSize(length: 4.4, width: 1.9, height: 1.3)
        case .supercar: return CarSize(length: 4.6, width: 2.0, height: 1.17)
        case .classic: return CarSize(length: 4.5, width: 1.7, height: 1.6)
        case .limousine: return CarSize(length: 8.5, width: 2.0, height: 1.5)
        case .pickup: return CarSize(length: 5.4, width: 2.0, height: 1.9)
        }
    }

    var word: String {
        switch self {
        case .family: return "family car"
        case .electric: return "electric car"
        case .suv: return "SUV"
        case .sports: return "sports car"
        case .classic: return "classic car"
        default: return rawValue
        }
    }

    var projectedMetres: Double { (size.length + size.width) * 3.0.squareRoot() / 2 }
}

public enum HomeParking {
    public static let extensionBase = 220_000.0
    public static let extensionWeeks = 3
    public static let extensionPlot = 600.0
    public static let bayWidth = 3.2

    public static let short = ParkingBay(length: 5.2, width: bayWidth, door: 2.1)
    public static let medium = ParkingBay(length: 6.2, width: bayWidth, door: 2.3)
    public static let long = ParkingBay(length: 8.6, width: bayWidth, door: 2.8)
    public static let drive = ParkingBay(length: 5.5, width: bayWidth, door: nil)
    public static let longDrive = ParkingBay(length: long.length, width: bayWidth, door: nil)
    public static let longDrives: Set<String> = ["nordic.5", "europe.4", "europe.5", "usa.5", "usa.6", "warm.5"]

    public static func driveBay(design: String, luxury: Bool) -> ParkingBay { luxury || longDrives.contains(design) ? longDrive : drive }

    public static func garageBay(design: String, luxury: Bool, extended: Bool) -> ParkingBay {
        let built: ParkingBay = luxury || design == "usa.5" ? long : (design == "nordic.5" || design == "usa.6" ? medium : short)
        return extended ? ParkingBay(length: long.length, width: bayWidth, door: max(built.door ?? 0, medium.door ?? 0)) : built
    }

    public static func verdict(_ style: CarStyle, _ bay: ParkingBay) -> ParkVerdict {
        let size = style.size
        if size.length > bay.length { return .tooLong(car: size.length, limit: bay.length) }
        if size.width > bay.width { return .tooWide(car: size.width, limit: bay.width) }
        if let door = bay.door, size.height > door { return .tooHigh(car: size.height, limit: door) }
        return .fits
    }

    public static func message(_ style: CarStyle, _ verdict: ParkVerdict, place: String = "garage") -> String {
        let metres = { (v: Double) in NumberStyle.home.rating(v) + " m" }
        switch verdict {
        case .fits: return ""
        case .tooLong(let car, let limit): return "The \(style.word) is \(metres(car)) long. This \(place) takes cars up to \(metres(limit))."
        case .tooWide(let car, let limit): return "The \(style.word) is \(metres(car)) wide. This \(place) takes cars up to \(metres(limit))."
        case .tooHigh(let car, let limit): return "The \(style.word) is \(metres(car)) high. This garage door is \(metres(limit))."
        case .full: return "Every space is taken."
        }
    }
}

public struct ParkingAdvice: Equatable, Sendable {
    public var verdict: ParkVerdict
    public var message: String
    public var driveHasRoom: Bool
    public var otherHome: String?
    public var canExtend: Bool
}

public extension GameEngine {
    func garageVerdict(_ carID: String, in key: String) -> ParkVerdict {
        guard let home = home(key), let car = cars().first(where: { $0.id == carID }) else { return .full }
        let bay = HomeParking.verdict(car.style, home.garageBay)
        guard bay == .fits else { return bay }
        return parkedCars(in: key).filter { !$0.onDrive && $0.id != carID }.count < home.garageSpaces ? .fits : .full
    }

    func parkingAdvice(_ carID: String, in key: String) -> ParkingAdvice? {
        guard let home = home(key), let car = cars().first(where: { $0.id == carID }) else { return nil }
        let verdict = garageVerdict(carID, in: key)
        guard verdict != .fits else { return nil }
        let drive = HomeParking.verdict(car.style, home.driveBay) == .fits && parkedCars(in: key).filter { $0.onDrive && $0.id != carID }.count < home.driveSpaces
        let other = homes().first { $0.id != key && !$0.isLet && $0.garageSpaces > 0 && garageVerdict(carID, in: $0.id) == .fits }
        let longer = garageExtensionCost(key) != nil && HomeParking.verdict(car.style, HomeParking.garageBay(design: home.designID, luxury: home.isLuxury, extended: true)) == .fits && verdict != .full
        return ParkingAdvice(verdict: verdict, message: HomeParking.message(car.style, verdict), driveHasRoom: drive, otherHome: other?.title, canExtend: longer)
    }

    func garageExtensionCost(_ key: String) -> Double? {
        guard let home = home(key), !home.isLet, !home.isRented, !home.isLuxury, home.garageSpaces > 0, home.garageBay.length < HomeParking.long.length,
              state.homesRecord.homes[key]?.garageReadyWeek == nil,
              let design = HomeCatalog.designs.first(where: { $0.id == home.designID }), design.plot >= HomeParking.extensionPlot else { return nil }
        return homeCurrency.scaledPrice(HomeParking.extensionBase)
    }

    func garageExtensionWeeksLeft(_ key: String) -> Int? {
        state.homesRecord.homes[key]?.garageReadyWeek.map { max(0, $0 - state.week) }
    }

    @discardableResult
    mutating func extendGarage(_ key: String) -> Result<Void, HomeRefusal> {
        guard let price = garageExtensionCost(key), let home = home(key) else { return .failure(.notPossible) }
        guard state.cash >= price else { return .failure(.notEnoughCash) }
        update { s, _, _ in
            Payments.playerPays(&s, price, label: "Longer garage: \(home.title)")
            s.books.add("oth", price)
            var record = s.homesRecord
            var setup = record.homes[key] ?? HomeSetup()
            setup.garageReadyWeek = s.week + HomeParking.extensionWeeks
            record.homes[key] = setup
            s.homesRecord = record
        }
        return .success(())
    }

    func garageLookPrice(_ look: GarageLook, for key: String) -> Double {
        let setup = state.homesRecord.homes[key]
        return look.basePrice == 0 || setup?.ownedLooks?.contains(look.rawValue) == true ? 0 : homeCurrency.scaledPrice(look.basePrice)
    }

    func garageLook(_ key: String) -> GarageLook { GarageLook(rawValue: state.homesRecord.homes[key]?.garageLook ?? "") ?? .simple }

    @discardableResult
    mutating func setGarageLook(_ look: GarageLook, in key: String) -> Result<Void, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        guard !home.isLet else { return .failure(.isLet) }
        guard home.garageSpaces > 0 else { return .failure(.noSpace) }
        let price = garageLookPrice(look, for: key)
        guard state.cash >= price else { return .failure(.notEnoughCash) }
        update { s, _, _ in
            if price > 0 {
                Payments.playerPays(&s, price, label: "Home: \(look.title) garage")
                s.books.add("oth", price)
            }
            var record = s.homesRecord
            var setup = record.homes[key] ?? HomeSetup()
            setup.garageLook = look.rawValue
            if look.basePrice > 0, setup.ownedLooks?.contains(look.rawValue) != true { setup.ownedLooks = (setup.ownedLooks ?? []) + [look.rawValue] }
            record.homes[key] = setup
            s.homesRecord = record
        }
        return .success(())
    }

    mutating func settleGarages() {
        for key in state.homesRecord.homes.keys.sorted() {
            guard let ready = state.homesRecord.homes[key]?.garageReadyWeek, ready <= state.week else { continue }
            update { s, _, _ in
                var record = s.homesRecord
                record.homes[key]?.garageReadyWeek = nil
                record.homes[key]?.garageExtended = true
                s.homesRecord = record
                s.note("The longer garage is ready.", tone: "n")
            }
        }
        let all = cars()
        var moved: [String] = []
        for home in homes() where !home.isLet {
            guard let setup = state.homesRecord.homes[home.id] else { continue }
            let wrong = setup.garage.compactMap { id in all.first { $0.id == id } }.filter { HomeParking.verdict($0.style, home.garageBay) != .fits }
            let long = setup.drive.compactMap { id in all.first { $0.id == id } }.filter { HomeParking.verdict($0.style, home.driveBay) != .fits }
            guard !wrong.isEmpty || !long.isEmpty else { continue }
            var room = home.driveSpaces - setup.drive.filter { id in all.contains { $0.id == id } && !long.contains { $0.id == id } }.count
            var toDrive: [String] = []
            moved += long.map { "\($0.title) is in storage" }
            for car in wrong {
                let outside = room > 0 && HomeParking.verdict(car.style, home.driveBay) == .fits
                if outside {
                    toDrive.append(car.id)
                    room -= 1
                }
                moved.append("\(car.title) \(outside ? "is on the drive" : "is in storage")")
            }
            update { s, _, _ in
                var record = s.homesRecord
                record.homes[home.id]?.garage.removeAll { id in wrong.contains { $0.id == id } }
                record.homes[home.id]?.drive.removeAll { id in long.contains { $0.id == id } }
                record.homes[home.id]?.drive += toDrive
                s.homesRecord = record
            }
        }
        if !moved.isEmpty {
            update { s, _, _ in s.note("Too big to stay parked: \(moved.joined(separator: ", ")).", tone: "n") }
        }
    }
}
