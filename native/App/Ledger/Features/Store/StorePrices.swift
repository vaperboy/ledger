import Simulation

@MainActor
struct StorePrices {
    private static var shelf: (day: Int, ids: Set<String>)?
    private let special: [String: GoldGood]
    private let onShelf: Set<String>

    init() {
        let session: StoreSession = StoreSession.shared
        var found: [String: GoldGood] = [:]
        for pick in session.limited { found[pick.id] = .limited(pick) }
        for deal in session.deals { found[deal.id] = .deal(deal) }
        special = found
        onShelf = Self.shelfIDs()
    }

    func good(_ id: String) -> GoldGood? {
        guard CharacterLibrary.isDrawn(id) else { return nil }
        if let found = special[id] { return found }
        guard let c = GoldCosmetics.cosmetic(id), c.source == .store || onShelf.contains(id), StoreRotation.price(c) != nil else { return nil }
        return .cosmetic(c)
    }

    func price(_ id: String) -> Int? { good(id)?.price }

    private static func shelfIDs() -> Set<String> {
        let day: Int = SeasonCatalog.today()
        if let shelf, shelf.day == day { return shelf.ids }
        let kinds: Set<String> = Set(StoreCollection.allCases.map { (c: StoreCollection) -> String in c.kind })
        let ids: Set<String> = Set(StoreRotation.eligible(today: day).filter { (c: GoldCosmetic) -> Bool in kinds.contains(c.item.kind.rawValue) }.map { (c: GoldCosmetic) -> String in c.id })
        shelf = (day, ids)
        return ids
    }
}
