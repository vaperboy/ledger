public enum ListingKind: String, Codable, Sendable, CaseIterable {
    case goods, equipmentOrVehicle, buildingForSale, buildingForRent, plot, wholeBusiness, businessShare, plotForRent

    public var isRent: Bool { self == .buildingForRent || self == .plotForRent }
}
