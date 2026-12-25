import Foundation

public struct CityTenantOffer: Equatable, Sendable, Identifiable {
    public var id: String
    public var kind: PeopleTuning.TenantKind
    public var name: String
    public var monthlyRent: Double
    public var stayMonths: Int
    public var conditionLostPerYear = 0.0
}

public struct CityTenantMonth: Equatable, Sendable {
    public var rent: Double
    public var wearPerWeek: Double
    public var complaint: Bool
    public var leaving: Bool
}

public enum CityTenants {
    public static func offers(unitID: String, month: Int, fairMonthlyRent: Double, surroundings: PeopleSurroundings, names: PeopleNames,
                              tuning: PeopleTuning = .bundled) -> [CityTenantOffer] {
        let shares = CityResidents.shares(surroundings, tuning: tuning)
        var left = tuning.tenants.kinds
        var found: [CityTenantOffer] = []
        while found.count < tuning.tenants.offers,
              let kind = PeopleDraw.pick("tenant|\(unitID)|\(month)|\(found.count)", left, id: { $0.id }, weight: { $0.weight * (shares[$0.stage] ?? 0) }) {
            left.removeAll { $0.id == kind.id }
            let id = "\(unitID)|\(month)|\(kind.id)"
            let surname = names.last.isEmpty ? "Berg" : names.last[PeopleDraw.index("name|\(id)", count: names.last.count)]
            found.append(CityTenantOffer(id: id, kind: kind, name: surname, monthlyRent: (fairMonthlyRent * Double(kind.rentPercent) / 100).rounded(),
                                         stayMonths: PeopleDraw.between("stay|\(id)", kind.stayMonths)))
        }
        return found
    }

    public static func complains(_ kind: PeopleTuning.TenantKind, key: String, monthsStayed: Int) -> Bool {
        PeopleDraw.unit("complaint|\(key)|\(monthsStayed)") < kind.complaintsPerYear / 12
    }

    public static let calmMonths = 6

    public static func complains(_ kind: PeopleTuning.TenantKind, key: String, monthsStayed: Int, talkedMonth: Int?) -> Bool {
        if let talkedMonth, monthsStayed > talkedMonth, monthsStayed <= talkedMonth + calmMonths { return false }
        return complains(kind, key: key, monthsStayed: monthsStayed)
    }

    public static func paysLate(_ kind: PeopleTuning.TenantKind, key: String, monthsStayed: Int) -> Bool {
        PeopleDraw.unit("late|\(key)|\(monthsStayed)") < kind.latePerYear / 12
    }

    public static func month(_ offer: CityTenantOffer, monthsStayed: Int) -> CityTenantMonth {
        CityTenantMonth(rent: offer.monthlyRent, wearPerWeek: offer.kind.wearPerWeek,
                        complaint: complains(offer.kind, key: offer.id, monthsStayed: monthsStayed),
                        leaving: monthsStayed >= offer.stayMonths)
    }
}
