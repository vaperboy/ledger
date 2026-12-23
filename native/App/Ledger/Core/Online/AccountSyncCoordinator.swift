import Foundation
import Observation
import Simulation
import OnlineLogic

@MainActor @Observable
final class AccountSyncCoordinator {
    static let shared = AccountSyncCoordinator()

    private(set) var state = AccountSyncState()
    @ObservationIgnored private var accountID: String?
    @ObservationIgnored private var flushing = false
    @ObservationIgnored var cashCorrection: (@MainActor (Double, Double) -> Void)?
    @ObservationIgnored private let clock: @MainActor () -> Double
    @ObservationIgnored private let canWrite: @MainActor () -> Bool

    init(clock: @escaping @MainActor () -> Double = { Date().timeIntervalSince1970 },
         canWrite: @escaping @MainActor () -> Bool = { OnlineLink.shared.canWrite }) {
        self.clock = clock
        self.canWrite = canWrite
    }

    func bind(accountID id: String) {
        guard accountID != id else { return }
        accountID = id
        state = AccountSyncState()
    }

    func signOut() {
        accountID = nil
        state.reset()
    }

    func run(_ trigger: AccountSyncTrigger, engine: GameEngine?, service: any AccountSyncService) async {
        guard accountID != nil else { return }
        if let engine, state.wantsSnapshot(trigger: trigger, gameWeek: engine.state.week, now: clock()),
           let snapshot = engine.accountSnapshot(), state.offer(snapshot) {
        }
        await flush(service: service)
    }

    func flush(service: any AccountSyncService) async {
        guard accountID != nil, !flushing else { return }
        flushing = true
        defer { flushing = false }
        while canWrite(), let snapshot = state.due(now: clock()) {
            let outcome = await send(snapshot, service: service)
            state.settle(outcome, sent: snapshot, now: clock(), random: Double.random(in: 0.5...1))
            if outcome == .unreachable || outcome == .signedOut { break }
        }
    }

    private func send(_ snapshot: AccountSnapshot, service: any AccountSyncService) async -> AccountSyncOutcome {
        do {
            let receipt = try await service.syncPlayerAccount(snapshot)
            if receipt.stale { return .stale }
            if let cash = receipt.cash, receipt.accepted { cashCorrection?(snapshot.cashCorrection(serverCash: cash), snapshot.walletBooked) }
            return receipt.accepted ? .accepted : .rejected
        } catch OnlineError.rejected(_) {
            return .rejected
        } catch OnlineError.notSignedIn {
            return .signedOut
        } catch {
            return .unreachable
        }
    }
}
