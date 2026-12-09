import GameCore
import Finance

extension GameState {
    func businessFlow(_ id: Int) -> Double {
        AccountingLedger.rows(self, businessID: id).reduce(0) { $0 + $1.amount }
    }

    var personalFlow: Double {
        let weeks = (rest[StateKey.accountingLedger] ?? .null).object
        let tagged = weeks.values.flatMap { $0.array }.reduce(0.0) { $0 + $1.array[0].double }
        return (cashFlow["me"] ?? 0) - tagged
    }
}
