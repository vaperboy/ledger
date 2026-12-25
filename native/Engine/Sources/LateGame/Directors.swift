import Foundation
import GameCore

public enum Directors {
    public static let finance = "acc"
    public static let people = "hr"
    public static let property = "prop"
    public static let roles = [finance, people, property]
}

public extension GameState {
    func directorSkill(_ role: String) -> Double? {
        guard let held = headOfficeStaff().first(where: { $0.role == role }) else { return nil }
        return min(1, max(0, (people[held.id]?.skill ?? 0) / 100))
    }

    var directorGroupCut: Double {
        min(1, Directors.roles.reduce(0) { $0 + (directorSkill($1) ?? 0) * LateTuning.bundled.directors.groupCut })
    }

    var directorRentCut: Double {
        (directorSkill(Directors.property) ?? 0) * LateTuning.bundled.directors.rentCut
    }

    var directorFeeShare: Double {
        hasHeadOffice(Directors.finance) ? LateTuning.bundled.directors.feeShare : 1
    }
}
