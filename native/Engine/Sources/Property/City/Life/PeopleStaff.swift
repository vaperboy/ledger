import Foundation

public struct PeopleStaffHome: Equatable, Sendable {
    public var placeID: String
    public var staffFlat: Bool
    public var distance: Int
    public var minutes: Int
    public var rent: Double
    public var askPercent: Int
    public var reason: CityPersonReason?
    public var looksElsewhere: Bool
}

public enum CityStaffHomes {
    public static func minutes(distance: Int, tramStop: Bool = false, tuning: PeopleTuning = .bundled) -> Int {
        let rules = tuning.staff
        if distance <= rules.walkLimit { return (distance + rules.walkPerMinute - 1) / rules.walkPerMinute }
        return (tramStop ? rules.transitWait / 2 : rules.transitWait) + (distance + rules.transitPerMinute - 1) / rules.transitPerMinute
    }

    public static func home(staffKey: String, monthlyWage: Double, homes: [PeopleHome], staffFlat: PeopleHome? = nil, paidPercent: Int = 0,
                            tramStop: Bool = false, tuning: PeopleTuning = .bundled) -> PeopleStaffHome? {
        let rules = tuning.staff
        let chosen = staffFlat ?? PeopleDraw.pick("staffhome|\(staffKey)", homes, id: { $0.placeID },
                                                  weight: { Double($0.residents) / pow(1 + Double($0.distance) / rules.distanceScale, 2) })
        guard let chosen else { return nil }
        let travel = minutes(distance: chosen.distance, tramStop: tramStop, tuning: tuning)
        let commute = max(0, Double(travel - rules.freeMinutes)) * rules.percentPerMinute
        let burden = monthlyWage > 0 ? chosen.rentPerPerson / monthlyWage : 0
        let rent = max(0, burden - rules.fairRentShare) * 100 * rules.percentPerRentPoint
        let asked = min(rules.mostPercent, Int((commute + rent).rounded()))
        let short = max(0, asked - paidPercent)
        let looks = short >= rules.lookElsewherePercent && PeopleDraw.unit("looks|\(staffKey)|\(chosen.placeID)") < rules.lookElsewhereChance
        return PeopleStaffHome(placeID: chosen.placeID, staffFlat: staffFlat != nil, distance: chosen.distance, minutes: travel, rent: chosen.rentPerPerson,
                               askPercent: asked, reason: asked == 0 ? nil : commute >= rent ? .commute : .rent, looksElsewhere: looks)
    }
}
