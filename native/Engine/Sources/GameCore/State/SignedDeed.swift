import Foundation

public struct SignedDeed: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id: Int
    public var title: String
    public var heading: String
    public var party: String
    public var amount: Double
    public var day: Int
    public var key: String
    public var signature: String

    public static let kept = 60

    public init(id: Int, title: String, heading: String, party: String, amount: Double, day: Int, key: String, signature: String) {
        self.id = id
        self.title = title
        self.heading = heading
        self.party = party
        self.amount = amount
        self.day = day
        self.key = key
        self.signature = signature
    }
}

public extension GameState {
    var signedDeeds: [SignedDeed] {
        get { (rest[StateKey.signedDeeds] ?? .null).decoded(as: [SignedDeed].self) ?? [] }
        set {
            let kept = Array(newValue.suffix(SignedDeed.kept))
            rest[StateKey.signedDeeds] = kept.isEmpty ? nil : JSONValue(encoding: kept)
        }
    }

    mutating func keepSignedDeed(title: String, heading: String, party: String, amount: Double, key: String, signature: String) {
        var all = signedDeeds
        all.append(SignedDeed(id: makeID(), title: title, heading: heading, party: party, amount: amount, day: contractDay, key: key, signature: signature))
        signedDeeds = all
    }

    mutating func rekeySignedDeeds(from old: String, to new: String) {
        var all = signedDeeds
        guard all.contains(where: { $0.key == old }) else { return }
        for i in all.indices where all[i].key == old { all[i].key = new }
        signedDeeds = all
    }
}
