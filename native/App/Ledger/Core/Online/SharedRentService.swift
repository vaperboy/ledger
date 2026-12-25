import Foundation
import Simulation

struct SharedRentDueWire: Decodable, Sendable {
    var lines: [SharedRentLine]
}

struct SharedRentAnswerWire: Decodable, Sendable {
    var lines: [SharedRentPaid]
}

extension SupabaseOnlineService {
    func rentDue() async throws -> SharedRentDueWire {
        try decode(SharedRentDueWire.self, try await rpcData("rent_due"))
    }

    func rentMonth(_ month: Int, week: Int) async throws -> SharedRentAnswerWire {
        try decode(SharedRentAnswerWire.self, try await rpcData("rent_month", ["p_month": month, "p_week": week]))
    }
}

@MainActor enum SharedRentSync {
    static func run(store: GameStore, service: SupabaseOnlineService) async {
        guard !store.isAdvancing, let reports = store.engine?.sharedRentReports else { return }
        for report in reports {
            do {
                let answer = try await service.rentMonth(report.month, week: report.week)
                store.act { (e: inout GameEngine) in e.settleSharedRent(month: report.month, paid: answer.lines) }
            } catch OnlineError.rejected(let why) where why == "implausible_rent_month" {
                store.act { (e: inout GameEngine) in e.settleSharedRent(month: report.month, paid: []) }
            } catch {
                return
            }
        }
        if let due = try? await service.rentDue() {
            store.act { (e: inout GameEngine) in e.applySharedRentDue(due.lines) }
        }
    }
}
