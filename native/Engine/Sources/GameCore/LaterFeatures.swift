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
    case placeProtection
    case placeContests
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
        .placeProtection,
        .placeContests,
    ]

    public static func offers(_ feature: LaterFeature) -> Bool { !hidden.contains(feature) }
}

public extension GameState {
    mutating func closeHiddenQuestions() {
        guard !LaterFeatures.offers(.franchise) else { return }
        for i in messages.indices where messages[i].status == "open" && messages[i].value("data")["id"].string == "g_franinq" {
            messages[i].status = "done"
            messages[i].isRead = true
            dequeueEvent(messages[i].id)
        }
    }
}
