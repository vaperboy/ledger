public enum LaterFeature: String, CaseIterable, Sendable {
    case trophiesAndCollections
    case marketResearch
    case assistantManager
    case franchise
    case footballClub
    case buildingCustomising
    case allPrices
    case discounts
    case ownProducts
    case companySwitching
    case deliveryVans
    case harbourWarehouse
}

public enum LaterFeatures {
    public static let hidden: Set<LaterFeature> = [
        .trophiesAndCollections,
        .marketResearch,
        .assistantManager,
        .franchise,
        .footballClub,
        .buildingCustomising,
        .allPrices,
        .discounts,
        .ownProducts,
        .companySwitching,
        .deliveryVans,
        .harbourWarehouse,
    ]

    public static func offers(_ feature: LaterFeature) -> Bool { !hidden.contains(feature) }
}
