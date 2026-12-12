import GameCore

public struct PitchWorld: Codable, Equatable, Sendable {
    public static let closedKept = 12

    public var pitches: [Pitch] = []
    public var nextID = 1
    public var spentOnPitches = 0.0

    public init() {}

    public func pitch(_ id: Int) -> Pitch? {
        pitches.first { $0.id == id }
    }

    public var open: [Pitch] { pitches.filter { $0.status == .open } }

    public mutating func replace(_ pitch: Pitch) {
        guard let index = pitches.firstIndex(where: { $0.id == pitch.id }) else { return }
        pitches[index] = pitch
    }

    public mutating func takeID() -> Int {
        defer { nextID += 1 }
        return nextID
    }

    public mutating func trimClosed() {
        let closed = pitches.filter { $0.status != .open }.map(\.id)
        guard closed.count > Self.closedKept else { return }
        let drop = Set(closed.prefix(closed.count - Self.closedKept))
        pitches.removeAll { drop.contains($0.id) }
    }

    public func heldFor(_ owner: OwnerRef) -> Double {
        VentureCents.amount(pitches.filter { $0.status == .open }.reduce(0) { $0 + VentureCents.cents($1.backed(by: owner)) })
    }
}

public extension GameState {
    var pitchWorld: PitchWorld {
        get { rest[StateKey.pitchWorld]?.decoded(as: PitchWorld.self) ?? PitchWorld() }
        set { rest[StateKey.pitchWorld] = JSONValue(encoding: newValue) }
    }
}
