import Foundation
import Property
import Simulation

struct PlaceAverageRow: Decodable, Equatable, Sendable {
    var area: Int
    var kind: String
    var sale: Int?
    var deals: Int
    var rent: Int?
    var lets: Int
    var asking: Int?
    var forSale: Int
    var demand: Int

    func sale(of place: CityPlaceRead) -> AveragePriceRead {
        read(basePrice: Double(place.place.basePrice), mille: sale, asking: asking)
    }

    func rent(of place: CityPlaceRead) -> AveragePriceRead {
        read(basePrice: Double(place.place.baseRent), mille: rent, asking: nil)
    }

    private func read(basePrice: Double, mille: Int?, asking: Int?) -> AveragePriceRead {
        AveragePriceRead(price: basePrice * Double(mille ?? demand) / 1000, estimated: mille == nil,
                         asking: asking.map { (m: Int) -> Double in basePrice * Double(m) / 1000 })
    }
}

struct RatioAverage: Decodable, Equatable, Sendable {
    var price: Double?
    var estimate: Double?
    var asking: Double?
    var deals: Int

    func read(value: Double) -> AveragePriceRead {
        AveragePriceRead(price: value * (price ?? estimate ?? 1000) / 1000, estimated: price == nil,
                         asking: asking.map { (m: Double) -> Double in value * m / 1000 })
    }
}

struct AmountAverage: Decodable, Equatable, Sendable {
    var price: Double?
    var estimate: Double?
    var asking: Double?
    var deals: Int

    var read: AveragePriceRead? {
        (price ?? estimate ?? asking).map { (amount: Double) -> AveragePriceRead in
            AveragePriceRead(price: amount, estimated: price == nil, asking: asking)
        }
    }
}

enum PropertyAverageKind: String, Sendable {
    case plot, buildingForSale, buildingForRent, company
}

protocol AveragesOnlineService: Sendable {
    func placeAverages(country: String, city: String) async throws -> [PlaceAverageRow]
    func marketAverage(_ kind: PropertyAverageKind, subject: String) async throws -> RatioAverage
    func listingAverage(_ listingID: String) async throws -> AmountAverage?
    func lookAverage(_ defID: String) async throws -> AmountAverage
}

extension SupabaseOnlineService {
    func placeAverages(country: String, city: String) async throws -> [PlaceAverageRow] {
        try decode([PlaceAverageRow].self, try await rpcData("place_averages", ["p_country": country, "p_city": city], read: true))
    }

    func marketAverage(_ kind: PropertyAverageKind, subject: String) async throws -> RatioAverage {
        try decode(RatioAverage.self, try await rpcData("market_average", ["p_kind": kind.rawValue, "p_subject": subject], read: true))
    }

    func listingAverage(_ listingID: String) async throws -> AmountAverage? {
        try decode(AmountAverage?.self, try await rpcData("listing_average", ["p_listing": listingID], read: true))
    }

    func lookAverage(_ defID: String) async throws -> AmountAverage {
        try decode(AmountAverage.self, try await rpcData("look_average", ["p_def": defID], read: true))
    }
}

extension AveragesOnlineService {
    func placeAverages(country: String, city: String) async throws -> [PlaceAverageRow] { [] }
    func marketAverage(_ kind: PropertyAverageKind, subject: String) async throws -> RatioAverage { throw OnlineError.offline }
    func listingAverage(_ listingID: String) async throws -> AmountAverage? { nil }
    func lookAverage(_ defID: String) async throws -> AmountAverage { throw OnlineError.offline }
}
