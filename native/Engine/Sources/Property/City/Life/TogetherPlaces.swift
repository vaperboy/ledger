public enum CityLandmarkKind: String, Codable, Sendable, CaseIterable {
    case theatre, station, mill
}

public enum CityRareKind: String, Codable, Sendable, CaseIterable {
    case corner, cinema, lighthouse
}

public enum CityPopupKind: String, Codable, Sendable, CaseIterable {
    case foodtruck, stall, christmas
}

public struct CityLandmark: Codable, Equatable, Sendable, Identifiable {
    public var placeID: String
    public var kind: CityLandmarkKind
    public var address: String
    public var floorM2: Int
    public var restored: Bool
    public var readyAt: Double?

    public var id: String { placeID }
}

public struct CityRarePlace: Codable, Equatable, Sendable, Identifiable {
    public var placeID: String
    public var kind: CityRareKind
    public var address: String
    public var taken: Bool

    public var id: String { placeID }
}

public struct CityPopup: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var placeID: String
    public var kind: CityPopupKind
    public var owner: String?
    public var mine: Bool
    public var company: String?
    public var endsAt: Double

    public func secondsLeft(now: Double) -> Double { max(0, endsAt - now) }
}

public struct CitySpecials: Codable, Equatable, Sendable {
    public var landmarks: [CityLandmark]
    public var rare: [CityRarePlace]
    public var popups: [CityPopup]
}

public struct CityPopupQuote: Codable, Equatable, Sendable, Identifiable {
    public var kind: CityPopupKind
    public var weekly: Int
    public var maxWeeks: Int
    public var refusal: String?

    public var id: CityPopupKind { kind }

    public func price(weeks: Int) -> Int { weekly * min(max(1, weeks), maxWeeks) }
}

public struct CityUseQuote: Codable, Equatable, Sendable, Identifiable {
    public var kind: BuildingKind
    public var cost: Int
    public var days: Int
    public var refusal: String?
    public var permit: Int? = nil

    public var id: BuildingKind { kind }
}

public struct CityCentreQuote: Codable, Equatable, Sendable {
    public var floorM2: Int
    public var units: Int
    public var unitM2: Int
    public var unitRent: Int
    public var anchorM2: Int
    public var anchorRent: Int
}
