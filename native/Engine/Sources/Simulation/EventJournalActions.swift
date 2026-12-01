import GameCore
import Finance
import Businesses

public extension GameEngine {
    mutating func takeJournal() -> [JournalEntry] {
        var out: [JournalEntry] = []
        update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in out = s.takeJournal() }
        return out
    }

    var journalIsEmpty: Bool { state.journalIsEmpty }
}
