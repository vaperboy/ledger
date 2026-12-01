import Foundation

@MainActor
final class TeamWallMemory {
    static let shared = TeamWallMemory()

    private(set) var leaving: [Int: Set<Int>] = [:]

    func expectLeave(companyID: Int, ids: [Int]) {
        leaving[companyID, default: []].formUnion(ids)
    }

    func take(companyID: Int) -> Set<Int> {
        defer { leaving[companyID] = nil }
        return leaving[companyID] ?? []
    }
}
