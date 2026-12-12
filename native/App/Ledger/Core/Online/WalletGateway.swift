import Foundation
import Observation
import GameCore
import Simulation

@MainActor @Observable
final class WalletGateway {
    static let shared = WalletGateway()

    private(set) var state: WalletWire?
    private(set) var note: String?
    private(set) var busy = false
    @ObservationIgnored private let actions: OnlineActions

    init(actions: OnlineActions = .shared) { self.actions = actions }

    func refresh() async {
        guard let service = ServerWorldStore.shared.service else { return }
        if let fresh = try? await service.walletState() { state = fresh }
    }

    func deposit(_ amount: Double, store: GameStore) async {
        guard !busy, amount.isFinite, amount > 0 else { return }
        busy = true
        defer { busy = false }
        let moved: Bool = store.act { (e: inout GameEngine) -> Bool in e.moveCashToWallet(amount) } ?? false
        guard moved else { note = "You do not have that much cash."; return }
        let spec = WriteSpec(op: "wallet_deposit", args: ["amount": .number(amount)], label: "Move money online", scope: "wallet.deposit",
                             overlay: nil, needsLiveLink: true, timeToLive: nil, expect: nil, key: "wd-" + UUID().uuidString)
        switch await actions.perform(spec) {
        case .done:
            note = nil
        case .rolledBack(let voice):
            store.act { (e: inout GameEngine) in e.returnCashFromWallet(amount) }
            note = voice.text
        case .pending:
            note = "The server has not confirmed yet. The money shows in your online account once it connects."
        }
        await refresh()
    }

    func withdraw(_ amount: Double, store: GameStore) async {
        guard !busy, amount.isFinite, amount > 0 else { return }
        busy = true
        defer { busy = false }
        let spec = WriteSpec(op: "wallet_withdraw", args: ["amount": .number(amount)], label: "Move money to your cash", scope: "wallet.withdraw",
                             overlay: nil, needsLiveLink: true, timeToLive: nil, expect: nil, key: "ww-" + UUID().uuidString)
        switch await actions.perform(spec) {
        case .done:
            note = nil
        case .rolledBack(let voice):
            note = voice.text
        case .pending:
            note = "The server has not confirmed yet."
        }
        await refresh()
    }
}
