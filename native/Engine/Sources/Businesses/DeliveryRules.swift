import Foundation
import GameCore
import PlayerMarket

public enum DeliverySpeed: String, CaseIterable, Sendable, Identifiable {
    case cheap, normal, fast
    public var id: String { rawValue }
}

public enum DeliveryRules {
    static let speedKey = "dsp"
    static let ownWarehouseKey = "whc"
    static let rentedSpaceKey = "wsp"
    static let rentedOutKey = "wro"

    public static let importSeller = "cp-market"
    public static let fastImportDays = 2
    public static let cheapLocalDays = 3
    public static let fastMostShare = 0.12
    public static let cheapMostShare = 0.04

    public static func choices(imported: Bool) -> [DeliverySpeed] { imported ? DeliverySpeed.allCases : [.cheap, .normal] }

    public static func speed(_ s: GameState, sellerID: String) -> DeliverySpeed {
        let stored = s.rest[speedKey]?[sellerID].string ?? ""
        return DeliverySpeed(rawValue: stored) ?? .normal
    }

    public static func setSpeed(_ s: inout GameState, sellerID: String, _ speed: DeliverySpeed) {
        var all = s.rest[speedKey]?.object ?? [:]
        all[sellerID] = speed == .normal ? nil : .string(speed.rawValue)
        s.rest[speedKey] = all.isEmpty ? nil : .object(all)
    }

    public static func days(_ speed: DeliverySpeed, imported: Bool) -> Int {
        switch speed {
        case .cheap: return imported ? GoodsMarket.rules.deliveryDays * 2 : cheapLocalDays
        case .normal: return imported ? GoodsMarket.rules.deliveryDays : 0
        case .fast: return imported ? fastImportDays : 0
        }
    }

    public static func feePerUnit(_ good: GoodID, price: Double, speed: DeliverySpeed, imported: Bool) -> Double {
        guard price > 0, speed != .normal, imported || speed == .cheap else { return 0 }
        let freight = TradeRoutes.table.freight(volume: GoodsMarket.good(good)?.volume ?? 0, price: price, distance: imported ? "regional" : "near")
        return speed == .fast ? min(freight, price * fastMostShare) : -min(freight / 2, price * cheapMostShare)
    }

    public static func carriagePerUnit(_ good: GoodID, price: Double, speed: DeliverySpeed, imported: Bool) -> Double {
        guard price > 0 else { return 0 }
        let freight = TradeRoutes.table.freight(volume: GoodsMarket.good(good)?.volume ?? 0, price: price, distance: imported ? "regional" : "near")
        return CentRounding.cents(min(freight, price / 2) + feePerUnit(good, price: price, speed: speed, imported: imported))
    }

    public static func importParts(_ good: GoodID, price: Double) -> (goods: Double, freight: Double, customs: Double) {
        let table = TradeRoutes.table
        let volume = GoodsMarket.good(good)?.volume ?? 0
        let priceClass = GoodsMarket.kindClass(of: good)
        let distance = GoodsMarket.importDistance
        let carried = table.freight(volume: volume, price: 0, distance: distance)
        let perUnitOfPrice = 1 + table.freight(volume: 0, price: 1, distance: distance) + table.customs(priceClass: priceClass, price: 1, distance: distance)
        let base = max(0, price - carried) / perUnitOfPrice
        let freight = CentRounding.cents(min(table.freight(volume: volume, price: base, distance: distance), price))
        let customs = CentRounding.cents(min(table.customs(priceClass: priceClass, price: base, distance: distance), price - freight))
        return (CentRounding.cents(price - freight - customs), freight, customs)
    }

    private static func codes(_ s: GameState, _ key: String) -> Set<String> { Set((s.rest[key]?.array ?? []).map(\.string)) }

    private static func store(_ s: inout GameState, _ key: String, _ countries: Set<String>) {
        guard codes(s, key) != countries else { return }
        s.rest[key] = countries.isEmpty ? nil : .array(countries.sorted().map { .string($0) })
    }

    public static func warehouseCountries(_ s: GameState) -> Set<String> { codes(s, ownWarehouseKey).union(codes(s, rentedSpaceKey)) }

    public static func rentedCountries(_ s: GameState) -> Set<String> { codes(s, rentedSpaceKey) }

    public static func setOwnWarehouses(_ s: inout GameState, _ countries: Set<String>) { store(&s, ownWarehouseKey, countries) }

    public static func setRentedSpace(_ s: inout GameState, _ countries: Set<String>) { store(&s, rentedSpaceKey, countries) }

    public static func rentedOutM2(_ s: GameState, placeID: String) -> Double { s.rest[rentedOutKey]?[placeID].double ?? 0 }

    public static func rentsOut(_ s: GameState) -> Bool { s.rest[rentedOutKey]?.object.isEmpty == false }

    public static func setRentedOut(_ s: inout GameState, _ squareMetres: [String: Double]) {
        let kept = squareMetres.filter { $0.value > 0 }
        s.rest[rentedOutKey] = kept.isEmpty ? nil : .object(kept.mapValues { .number($0) })
    }

    public static func importFactor(_ s: GameState, countryCode: String) -> Double {
        warehouseCountries(s).contains(countryCode) ? 1 - GoodsMarket.rules.trade.warehouseSaving : 1
    }
}

extension LocalGoods {
    public static let pleasing: Set<String> = [
        "bread", "flour", "grain", "milk", "cheese", "meat", "salmon", "vegetables", "fruit", "greens", "potatoes", "citrus",
        "coffee", "chocolate", "wine", "beer", "oliveOil", "furniture", "clothes", "fabric",
    ]
    public static let importedMost = 6.0

    public static func importedShare(_ s: GameState, companyID: Int) -> Double? {
        let fresh = SupplierBook.contracts(s, companyID: companyID).filter { pleasing.contains($0.good.rawValue) }
        guard !fresh.isEmpty else { return nil }
        return Double(fresh.filter { $0.sellerID == DeliveryRules.importSeller }.count) / Double(fresh.count)
    }

    public static func qualityChange(_ s: GameState, _ co: Company) -> Double {
        -importedMost * (importedShare(s, companyID: co.id) ?? 0)
    }
}
