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
    case weeklyPlan
    case inventedDayOffers
    case closeForAWhile
    case placeProtection
    case placeContests
    case companyShowcase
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
        .weeklyPlan,
        .inventedDayOffers,
        .closeForAWhile,
        .placeProtection,
        .placeContests,
        .companyShowcase,
    ]

    public static func offers(_ feature: LaterFeature) -> Bool { !hidden.contains(feature) }
}

public extension GameState {
    mutating func closeHiddenQuestions() {
        guard !LaterFeatures.offers(.franchise) else { return }
        closeQuestions { $0.value("data")["id"].string == "g_franinq" }
    }

    mutating func closeQuestions(where hidden: (Message) -> Bool) {
        for i in messages.indices where messages[i].status == "open" && hidden(messages[i]) {
            messages[i].status = "done"
            messages[i].isRead = true
            dequeueEvent(messages[i].id)
        }
    }
}
