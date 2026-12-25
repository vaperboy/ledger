import Foundation
import GameCore
import Finance
import Businesses
import Simulation

enum TeamNoteQueue {
    static let key = "ledger.teamNotes.pending"
    static let sender = "Magnate team"

    static func pending(_ defaults: UserDefaults = .standard) -> [String] { defaults.stringArray(forKey: key) ?? [] }

    static func add(_ note: String, _ defaults: UserDefaults = .standard) {
        defaults.set(Array((pending(defaults) + [note]).suffix(20)), forKey: key)
    }

    static func clear(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}

extension GameStore {
    func addTeamNote(_ note: String) {
        TeamNoteQueue.add(note)
        deliverTeamNotes()
    }

    func deliverTeamNotes() {
        let notes: [String] = TeamNoteQueue.pending()
        guard engine != nil, !notes.isEmpty else { return }
        let delivered: Bool? = act { (e: inout GameEngine) -> Bool in
            e.update { (s: inout GameState, _: GameData, _: FinanceContext) in
                for note in notes { s.addMessage(from: TeamNoteQueue.sender, title: note, body: "", tone: "good", route: .inbox) }
            }
            return true
        }
        if delivered != nil { TeamNoteQueue.clear() }
    }
}
