import Foundation
import Observation
import OnlineLogic

@MainActor @Observable
final class AccountGate {
    static let shared = AccountGate()

    private(set) var asked: PlayAction?
    @ObservationIgnored var isGuest: @MainActor () -> Bool = { false }
    @ObservationIgnored var cityIsShared: @MainActor () -> Bool = { false }

    func stops(_ action: PlayAction) -> Bool {
        guard AccountNeeds.stops(action, guest: isGuest()) else { return false }
        asked = action
        return true
    }

    func refused(call: String, op: String?) {
        guard let action = op.map(AccountNeeds.action(op:)) ?? AccountNeeds.action(call: call) else { return }
        _ = stops(action)
    }

    func close() { asked = nil }
}
