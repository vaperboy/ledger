import Foundation

public struct CityServiceCustomer: Equatable, Sendable {
    public var companyID: Int
    public var trade: String
    public var street: String
    public var placeID: String

    public init(companyID: Int, trade: String, street: String, placeID: String) {
        self.companyID = companyID
        self.trade = trade
        self.street = street
        self.placeID = placeID
    }
}

public struct CityStreetHold: Equatable, Sendable {
    public var street: String
    public var trade: String
    public var companyID: Int
    public var placeIDs: [String]
    public var sharePercent: Int
    public var travelPercent: Int
}

public enum CityServiceAreas {
    public static func street(address: String, area: CityArea) -> String {
        let words = address.split(separator: " ").filter { !$0.contains(where: \.isNumber) }
        return "\(area.rawValue):\(words.isEmpty ? address : words.joined(separator: " "))"
    }

    public static func travelPercent(customersOnStreet count: Int, tuning: CityServicesTuning = .bundled) -> Int {
        max(tuning.areas.densityFloorPercent, 100 - tuning.areas.densityStepPercent * max(0, count - 1))
    }

    private struct Key: Hashable {
        var street: String
        var trade: String
    }

    private static func grouped(_ customers: [CityServiceCustomer], tuning: CityServicesTuning) -> [Key: [Int: Set<String>]] {
        var found: [Key: [Int: Set<String>]] = [:]
        for customer in customers where tuning.areas.trades.contains(customer.trade) {
            found[Key(street: customer.street, trade: customer.trade), default: [:]][customer.companyID, default: []].insert(customer.placeID)
        }
        return found
    }

    public static func holds(_ customers: [CityServiceCustomer], tuning: CityServicesTuning = .bundled) -> [CityStreetHold] {
        grouped(customers, tuning: tuning).compactMap { key, companies -> CityStreetHold? in
            let total = companies.values.reduce(0) { $0 + $1.count }
            guard let best = companies.min(by: { ($1.value.count, $0.key) < ($0.value.count, $1.key) }),
                  best.value.count >= tuning.areas.minCustomers, best.value.count * 100 > total * tuning.areas.winSharePercent else { return nil }
            return CityStreetHold(street: key.street, trade: key.trade, companyID: best.key, placeIDs: best.value.sorted(),
                                  sharePercent: best.value.count * 100 / total,
                                  travelPercent: travelPercent(customersOnStreet: best.value.count, tuning: tuning))
        }
        .sorted { ($0.street, $0.trade) < ($1.street, $1.trade) }
    }

    public static func companyTravelPercent(_ companyID: Int, trade: String, customers: [CityServiceCustomer],
                                            tuning: CityServicesTuning = .bundled) -> Int {
        let counts = grouped(customers, tuning: tuning).filter { $0.key.trade == trade }.compactMap { $0.value[companyID]?.count }
        let total = counts.reduce(0, +)
        guard total > 0 else { return 100 }
        return counts.reduce(0) { $0 + $1 * travelPercent(customersOnStreet: $1, tuning: tuning) } / total
    }
}
