import Foundation
import GameCore

public extension GameEngine {
    var signedDeeds: [SignedDeed] { state.signedDeeds.reversed() }

    func signedDeeds(key: String) -> [SignedDeed] { signedDeeds.filter { $0.key == key } }

    mutating func keepSignedDeed(title: String, heading: String, party: String, amount: Double, key: String, signature: String) {
        update { s, _, _ in s.keepSignedDeed(title: title, heading: heading, party: party, amount: amount, key: key, signature: signature) }
    }

    mutating func rekeySignedDeeds(from old: String, to new: String) {
        update { s, _, _ in s.rekeySignedDeeds(from: old, to: new) }
    }
}
