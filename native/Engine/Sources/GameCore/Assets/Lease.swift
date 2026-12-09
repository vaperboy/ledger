
public enum LeaseSide: String, Codable, Sendable {
    case landlord, tenant
}

public enum LeaseEndReason: String, Codable, Sendable {
    case noticeElapsed, evicted
}

public struct Lease: Equatable, Codable, Sendable, Identifiable {
    public static let missedPaymentsForEviction = 2

    public var id: Int
    public var building: AssetRef
    public var landlord: OwnerRef
    public var tenant: OwnerRef
    public var monthlyRent: Double
    public var termMonths: Int
    public var startDay: Int
    public var nextRentDueDay: Int
    public var missedPayments: Int
    public var arrears: Double = 0
    public var noticeGivenBy: LeaseSide?
    public var endsOnDay: Int?

    public init(id: Int, building: AssetRef, landlord: OwnerRef, tenant: OwnerRef, monthlyRent: Double, termMonths: Int, startDay: Int, nextRentDueDay: Int,
                missedPayments: Int = 0, arrears: Double = 0, noticeGivenBy: LeaseSide? = nil, endsOnDay: Int? = nil) {
        self.id = id
        self.building = building
        self.landlord = landlord
        self.tenant = tenant
        self.monthlyRent = monthlyRent
        self.termMonths = termMonths
        self.startDay = startDay
        self.nextRentDueDay = nextRentDueDay
        self.missedPayments = missedPayments
        self.arrears = arrears
        self.noticeGivenBy = noticeGivenBy
        self.endsOnDay = endsOnDay
    }

    public var termEndDay: Int { startDay + termMonths * MarketCalendar.monthDays }

    public var canBeEvicted: Bool { missedPayments >= Self.missedPaymentsForEviction }

    public func side(of party: OwnerRef) -> LeaseSide? {
        if party == landlord { return .landlord }
        if party == tenant { return .tenant }
        return nil
    }
}
