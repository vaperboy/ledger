import Foundation
import GameCore

public extension GameState {
    static let lateKey = "late"

    var lateDay: Int { week * 7 + day }

    var liveCompanyCount: Int { companies.filter { $0.status.isLive }.count }

    func cityEffects(_ key: String) -> CityEffectInputs {
        let town = rest[Self.lateKey]?["fx"][key] ?? .null
        func paid(_ kind: String) -> Bool? { town[kind].isNull ? nil : town[kind].bool }
        return CityEffectInputs(stadiumUpkeepPaid: paid("stadium"), bridgeUpkeepPaid: paid("bridge"), airportUpkeepPaid: paid("airport"),
                                eventToday: !town["event"].isNull && town["event"].int == lateDay)
    }

    var newPlayerProtection: Bool {
        NewPlayerRule.isProtected(playerDay: lateDay, level: 0) && rest[Self.lateKey]?["grown"].bool != true
    }

    var groupCostPhase: Double {
        guard let start = rest[Self.lateKey]?["gs"], !start.isNull else { return 0 }
        return GroupCostRule.phase(daysSinceStart: lateDay - start.int)
    }

    var groupCostRate: Double {
        GroupCostRule.rate(companies: liveCompanyCount) * groupCostPhase * (1 - directorGroupCut)
    }

    mutating func sweepLateGame(level: Int) {
        var value = rest[Self.lateKey] ?? .object([:])
        if level >= LateTuning.bundled.newPlayer.level { value["grown"] = .bool(true) }
        var announce = false
        if value["gs"].isNull {
            announce = liveCompanyCount > LateTuning.bundled.group.freeCompanies
            let start = announce ? lateDay : lateDay - LateTuning.bundled.group.phaseDays
            value["gs"] = .number(Double(start))
        }
        rest[Self.lateKey] = value
        if announce {
            let target = (GroupCostRule.rate(companies: liveCompanyCount) * 100 * 10).rounded() / 10
            addMessage(from: "Your accountant", title: "Running a large group now costs more",
                       body: "Groups with more than \(LateTuning.bundled.group.freeCompanies) companies pay extra running costs. Yours will reach \(target)% of costs over the next \(LateTuning.bundled.group.phaseDays) days.")
        }
    }
}
