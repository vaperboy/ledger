import Foundation
import GameCore

public enum HeadSlot: String, CaseIterable, Sendable { case beard, glasses, hat, mask, scarf, neck }

public struct HeadWearItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var slot: HeadSlot
    public var trades: [String]
    public var how: String
    public var isEarned: Bool { !trades.isEmpty }
}

public enum HeadWear {
    public static let weeksInTrade = 4
    public static let reputationInTrade = 55.0

    public static let all: [HeadWearItem] = [
        free("beard.trimmed", "Trimmed beard", .beard),
        free("glasses.round", "Round glasses", .glasses),
        free("glasses.reader", "Reading glasses", .glasses),
        free("glasses.square", "Square glasses", .glasses),
        free("hat.cap", "Cap", .hat),
        free("hat.flatcap", "Flat cap", .hat),
        free("hat.beanie", "Beanie", .hat),
        free("hat.beret", "Beret", .hat),
        free("hat.sunhat", "Sun hat", .hat),
        free("scarf.mustard", "Mustard scarf", .scarf),
        free("scarf.navy", "Navy scarf", .scarf),
        earned("hat.chef", "Chef hat", ["restaurant", "bakery"], "Run a restaurant or bakery well"),
        earned("hat.hardhat", "Hard hat", ["construction", "realdev"], "Run a building company well"),
        earned("hat.captain", "Captain's cap", ["shipping"], "Run a shipping company well"),
        earned("hat.pilot", "Pilot's cap", ["airline"], "Run an airline well"),
        earned("hat.surgeon", "Surgical cap", ["dental", "physio", "vet"], "Run a dental, physio or vet practice well"),
        earned("hat.farmer", "Field hat", ["farm", "vineyard"], "Run a farm or vineyard well"),
    ]

    public static func item(_ id: String) -> HeadWearItem? { all.first { $0.id == id } }

    public static func clean(_ ids: [String]) -> [String] {
        HeadSlot.allCases.compactMap { slot in ids.first { item($0)?.slot == slot } }
    }

    public static func wearing(_ id: String, over ids: [String]) -> [String] {
        guard let new = item(id) else { return ids }
        return clean([id] + ids.filter { item($0)?.slot != new.slot })
    }

    static func free(_ id: String, _ title: String, _ slot: HeadSlot) -> HeadWearItem {
        HeadWearItem(id: id, title: title, slot: slot, trades: [], how: "Free")
    }

    static func earned(_ id: String, _ title: String, _ trades: [String], _ how: String) -> HeadWearItem {
        HeadWearItem(id: id, title: title, slot: .hat, trades: trades, how: how)
    }

    public static func earned(_ companies: [Company], week: Int) -> Set<String> {
        let good = Set(companies.filter { company in
            guard company.status.isLive, let opened = company.openedWeek else { return false }
            return week - opened >= weeksInTrade && company.reputation >= reputationInTrade
        }.map(\.type))
        return Set(all.filter { !good.isDisjoint(with: $0.trades) }.map(\.id))
    }
}
