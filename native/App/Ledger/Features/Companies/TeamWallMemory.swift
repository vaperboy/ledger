import Foundation

@MainActor
final class TeamWallMemory {
    static let shared = TeamWallMemory()

    private(set) var leaving: Set<Int> = []

    func expectLeave(_ personID: Int?) {
        if let personID { leaving.insert(personID) }
    }

    func consumeLeave(_ personID: Int) -> Bool {
        leaving.remove(personID) != nil
    }
}
