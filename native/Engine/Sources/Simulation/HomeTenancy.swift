import Foundation
import GameCore
import Countries
import Property

public struct HomeLeaseRow: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var tenant: Bool
    public var buildingID: Int
    public var design: String
    public var countryCode: String
    public var city: String
    public var district: String
    public var title: String
    public var monthlyRent: Double
    public var termMonths: Int
    public var periodsPaid: Int
    public var missed: Int
    public var arrears: Double
    public var active: Bool
    public var otherName: String
    public var evictable: Bool
    public var noticeGiven: Bool? = nil
    public var arrived: Double? = nil
    public var arrivedAt: Double? = nil
    public var unpaid: Bool? = nil

    public init(id: String, tenant: Bool, buildingID: Int, design: String, countryCode: String, city: String, district: String, title: String, monthlyRent: Double, termMonths: Int,
                periodsPaid: Int, missed: Int, arrears: Double, active: Bool, otherName: String, evictable: Bool) {
        self.id = id
        self.tenant = tenant
        self.buildingID = buildingID
        self.design = design
        self.countryCode = countryCode
        self.city = city
        self.district = district
        self.title = title
        self.monthlyRent = monthlyRent
        self.termMonths = termMonths
        self.periodsPaid = periodsPaid
        self.missed = missed
        self.arrears = arrears
        self.active = active
        self.otherName = otherName
        self.evictable = evictable
    }
}

public struct HomeTenancy: Codable, Equatable, Sendable {
    public var lease: HomeLeaseRow
    public var localID: Int

    public var key: String { HomeKey.rented(localID) }
}

enum HomeLeases {
    static let tenantPrefix = "home-lease-"
    static let neverDue = Int.max / 2

    static func isPlayerTenant(_ owner: OwnerRef) -> Bool {
        if case .player(let id) = owner { return id.hasPrefix(tenantPrefix) }
        return false
    }
}

public extension GameEngine {
    func homeRentAverage(_ classID: HomeClassID, countryCode: String) -> Double? {
        homeDesignAverage(classID, countryCode: countryCode).map { ($0 * MarketCatalog.fairRentShare).rounded() }
    }

    func homeTenancy(buildingID: Int) -> HomeTenancy? { state.homesRecord.tenancies.first { !$0.lease.tenant && $0.lease.buildingID == buildingID } }

    func homeLettingsToPlayers() -> [HomeLeaseRow] { state.homesRecord.tenancies.filter { !$0.lease.tenant }.map(\.lease) }

    func homeTenancyKeys() -> [String] { state.homesRecord.tenancies.filter(\.lease.tenant).map(\.key) }

    mutating func applyHomeLeases(_ rows: [HomeLeaseRow]) {
        for row in rows {
            let known = state.homesRecord.tenancies.first { $0.lease.id == row.id }
            if row.active {
                if !row.tenant { handOver(buildingID: row.buildingID, leaseID: row.id, rent: row.monthlyRent, termMonths: row.termMonths) }
                guard known?.lease != row else { continue }
                update { s, _, _ in
                    var record = s.homesRecord
                    let localID = known?.localID ?? s.makeID()
                    record.tenancies.removeAll { $0.lease.id == row.id }
                    record.tenancies.append(HomeTenancy(lease: row, localID: localID))
                    s.homesRecord = record
                }
            } else if let known {
                update { s, _, _ in
                    var record = s.homesRecord
                    record.tenancies.removeAll { $0.lease.id == row.id }
                    if row.tenant {
                        record.homes[known.key] = nil
                        record.shown[known.key] = nil
                        if record.main == known.key { record.main = nil }
                    } else {
                        s.leases.removeAll { $0.tenant == .player(HomeLeases.tenantPrefix + row.id) }
                    }
                    s.homesRecord = record
                }
            }
        }
    }

    private mutating func handOver(buildingID: Int, leaseID: String, rent: Double, termMonths: Int) {
        let ref = AssetRef(kind: .building, id: buildingID)
        let tenant = OwnerRef.player(HomeLeases.tenantPrefix + leaseID)
        guard state.building(ref) != nil, state.lease(on: ref)?.tenant != tenant else { return }
        if let offer = rentOffer(ref) { _ = withdrawMarketListing(offer.listingID) }
        update { s, _, _ in
            let today = s.marketToday
            let mine = s.playerOwner
            s.leases.removeAll { $0.building == ref && $0.landlord == mine }
            let leaseNumber = s.makeID()
            s.leases.append(Lease(id: leaseNumber, building: ref, landlord: s.playerOwner, tenant: tenant, monthlyRent: rent, termMonths: max(1, termMonths), startDay: today,
                                  nextRentDueDay: today + HomeLeases.neverDue))
            if s.homesRecord.main == HomeKey.building(buildingID) {
                var record = s.homesRecord
                record.main = nil
                s.homesRecord = record
            }
        }
    }
}
