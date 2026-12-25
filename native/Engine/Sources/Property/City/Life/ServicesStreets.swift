import Foundation

public enum CityTripPurpose: String, Codable, Sendable {
    case delivery, job
}

public struct CityTrip: Equatable, Sendable {
    public var id: String
    public var companyID: Int
    public var purpose: CityTripPurpose
    public var fromPlaceID: String
    public var toPlaceID: String
    public var startMinute: Int
    public var minutes: Int

    public init(id: String, companyID: Int, purpose: CityTripPurpose, fromPlaceID: String, toPlaceID: String, startMinute: Int, minutes: Int) {
        self.id = id
        self.companyID = companyID
        self.purpose = purpose
        self.fromPlaceID = fromPlaceID
        self.toPlaceID = toPlaceID
        self.startMinute = startMinute
        self.minutes = minutes
    }
}

public struct CityVan: Equatable, Sendable {
    public var trip: CityTrip
    public var progressPercent: Int
}

public struct CityStreetHomes: Equatable, Sendable {
    public var street: String
    public var residents: Int

    public init(street: String, residents: Int) {
        self.street = street
        self.residents = residents
    }
}

public enum CityStreetLife {
    public static func vans(_ trips: [CityTrip], owned: [Int: Int], minute: Int, tuning: CityServicesTuning = .bundled) -> [CityVan] {
        var queues: [Int: [CityTrip]] = [:]
        for trip in trips where trip.minutes > 0 && minute >= trip.startMinute && minute < trip.startMinute + trip.minutes {
            queues[trip.companyID, default: []].append(trip)
        }
        for (company, list) in queues {
            let most = min(max(0, owned[company] ?? 0), tuning.streets.vansPerCompany)
            queues[company] = Array(list.sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }.prefix(most))
        }
        var found: [CityVan] = []
        for turn in 0..<max(0, tuning.streets.vansPerCompany) {
            for company in queues.keys.sorted() {
                guard found.count < tuning.streets.vansInCity, let list = queues[company], list.indices.contains(turn) else { continue }
                let trip = list[turn]
                found.append(CityVan(trip: trip, progressPercent: (minute - trip.startMinute) * 100 / trip.minutes))
            }
        }
        return found
    }

    public static func walkers(_ homes: [CityStreetHomes], hour: Int, tuning: CityServicesTuning = .bundled) -> [String: Int] {
        let hours = tuning.streets.walkPercentByHour
        guard hours.indices.contains(hour) else { return [:] }
        var residents: [String: Int] = [:]
        for home in homes { residents[home.street, default: 0] += max(0, home.residents) }
        return residents.compactMapValues { count in
            let out = min(tuning.streets.walkersPerStreet, (count * hours[hour] + 99) / 100)
            return out > 0 ? out : nil
        }
    }
}
