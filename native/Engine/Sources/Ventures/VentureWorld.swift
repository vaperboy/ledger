import GameCore

public struct VentureWorld: Codable, Equatable, Sendable {
    public static let noticesKept = 40

    public var ventures: [Venture] = []
    public var nextID = 1
    public var seeded = false
    public var notices: [VentureNotice] = []

    public init() {}

    public func venture(_ id: VentureID) -> Venture? {
        ventures.first { $0.id == id }
    }

    public mutating func replace(_ venture: Venture) {
        guard let index = ventures.firstIndex(where: { $0.id == venture.id }) else { return }
        ventures[index] = venture
    }

    public mutating func takeID() -> VentureID {
        defer { nextID += 1 }
        return VentureID(rawValue: nextID)
    }

    public mutating func addNotices(_ list: [VentureNotice]) {
        notices.append(contentsOf: list)
        if notices.count > Self.noticesKept { notices.removeFirst(notices.count - Self.noticesKept) }
    }
}

public extension GameState {
    var ventureWorld: VentureWorld {
        get { rest[StateKey.ventureWorld]?.decoded(as: VentureWorld.self) ?? VentureWorld() }
        set { rest[StateKey.ventureWorld] = JSONValue(encoding: newValue) }
    }
}

public enum VentureStakes {
    public static func value(_ state: GameState) -> Double {
        guard state.rest[StateKey.ventureWorld] != nil || state.rest[StateKey.pitchWorld] != nil else { return 0 }
        let owner = state.playerOwner
        let world = state.ventureWorld
        let stakes = world.ventures.reduce(0) { $0 + VentureValuation.stakeValue(venture: $1, owner: owner, marketValues: [:]) }
        let owed = world.ventures.reduce(0) { $0 + ($1.company?.runner == owner ? $1.company?.bookValue ?? 0 : 0) }
        return stakes + state.pitchWorld.heldFor(owner) - owed
    }
}
