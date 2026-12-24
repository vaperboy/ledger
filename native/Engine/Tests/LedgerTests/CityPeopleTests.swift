import XCTest
import Property

final class CityPeopleTests: XCTestCase {
    private let names = PeopleNames(first: ["Ada", "Bo", "Cai", "Dina", "Eli"], last: ["Haug", "Lie", "Moe", "Ruud", "Vik"])
    private let tuning = PeopleTuning.bundled

    private func home(_ id: String, residents: Int = 40, distance: Int = 100, rent: Double = 500, area: CityArea = .suburbs,
                      school: Int? = nil, noisy: Bool = false, level: Double = 1) -> PeopleHome {
        PeopleHome(placeID: id, residents: residents, rentPerPerson: rent, distance: distance,
                   surroundings: PeopleSurroundings(area: area, schoolDistance: school, rentLevel: level, noisy: noisy))
    }

    private func town() -> [PeopleHome] { (0..<30).map { home("NO.oslo.\($0)", distance: 60 + $0 * 20) } }

    private func shop(_ id: String = "shop", price: Double = 1, quality: Double = 70, wait: Double = 0, open: Bool = true, distance: Int = 100) -> PeopleShop {
        PeopleShop(placeID: id, name: id, category: "food", distance: distance, priceLevel: price, quality: quality, waitShare: wait, open: open)
    }

    func testTheSamePlaceAndSeedAlwaysGivesTheSamePerson() {
        let here = home("NO.oslo.4")
        let first = CityResidents.residents(of: here, names: names)
        XCTAssertEqual(first.count, 40)
        XCTAssertEqual(first, CityResidents.residents(of: here, names: names))
        XCTAssertEqual(first[7], CityResidents.person(home: here, index: 7, names: names))
        XCTAssertEqual(Set(first.map(\.id)).count, 40)
        for person in first {
            let ages = tuning.stage(person.stage).ages
            XCTAssertTrue(person.age >= ages[0] && person.age <= ages[1], person.id)
        }
    }

    func testADayHasAJobAndAShopWithAReasonAndStaysStable() {
        let people = CityResidents.residents(of: home("NO.oslo.4"), names: names)
        let work = [PeopleWorkplace(placeID: "w1", kind: .office, jobs: 30, distance: 200)]
        let shops = [shop("near", distance: 40), shop("cheap", price: 0.7, distance: 400)]
        var reasons = Set<CityPersonReason>()
        for person in people {
            let day = CityShopping.day(person, workplaces: work, shops: shops)
            XCTAssertEqual(day, CityShopping.day(person, workplaces: work, shops: shops.reversed()))
            XCTAssertFalse(day.job.isEmpty)
            XCTAssertEqual(day.shopping.count, 1)
            let choice = day.shopping[0]
            if choice.shop.placeID == "near" { XCTAssertNotEqual(choice.reason, .cheapest) }
            reasons.insert(choice.reason)
        }
        XCTAssertTrue(reasons.contains(.closest))
        XCTAssertTrue(reasons.contains(.cheapest))
        XCTAssertEqual(CityShopping.day(people[0], workplaces: [], shops: [shop()]).shopping[0].reason, .onlyOne)
    }

    func testRegularsLeaveForTheRealCause() {
        let good = CityShopping.regulars(of: shop(), homes: town(), names: names)
        XCTAssertGreaterThan(good.count, 0)
        XCTAssertGreaterThan(good.friends, 0)
        XCTAssertEqual(good.lostCount, 0)
        XCTAssertEqual(good, CityShopping.regulars(of: shop(), homes: town().reversed(), names: names))
        let cases: [(PeopleShop, CityPersonReason)] = [(shop(wait: 0.9), .queue), (shop(price: 1.8), .price), (shop(quality: 5), .quality), (shop(open: false), .closed)]
        for (bad, reason) in cases {
            let read = CityShopping.regulars(of: bad, homes: town(), names: names)
            XCTAssertEqual(read.count, 0, reason.rawValue)
            XCTAssertEqual(read.friends, 0)
            XCTAssertEqual(read.lost, [reason: good.count])
        }
    }

    func testStaffLivingFarOrDearAskForMoreAndAStaffFlatHelps() throws {
        let near = try XCTUnwrap(CityStaffHomes.home(staffKey: "1.7", monthlyWage: 3000, homes: [home("near", distance: 300)]))
        XCTAssertEqual(near.askPercent, 0)
        XCTAssertNil(near.reason)
        XCTAssertFalse(near.looksElsewhere)
        let far = try XCTUnwrap(CityStaffHomes.home(staffKey: "1.7", monthlyWage: 3000, homes: [home("far", distance: 12_000)]))
        XCTAssertGreaterThan(far.askPercent, 0)
        XCTAssertEqual(far.reason, .commute)
        let dear = try XCTUnwrap(CityStaffHomes.home(staffKey: "1.7", monthlyWage: 3000, homes: [home("dear", distance: 300, rent: 1500)]))
        XCTAssertEqual(dear.reason, .rent)
        XCTAssertGreaterThan(dear.askPercent, 0)
        let flat = try XCTUnwrap(CityStaffHomes.home(staffKey: "1.7", monthlyWage: 3000, homes: [home("far", distance: 12_000)],
                                                     staffFlat: home("flat", distance: 200, rent: 0)))
        XCTAssertTrue(flat.staffFlat)
        XCTAssertEqual(flat.askPercent, 0)
        let looking = (0..<50).compactMap { CityStaffHomes.home(staffKey: "1.\($0)", monthlyWage: 3000, homes: [home("far", distance: 12_000)]) }
        XCTAssertTrue(looking.contains { $0.looksElsewhere })
        let paid = (0..<50).compactMap { CityStaffHomes.home(staffKey: "1.\($0)", monthlyWage: 3000, homes: [home("far", distance: 12_000)], paidPercent: 20) }
        XCTAssertFalse(paid.contains { $0.looksElsewhere })
    }

    func testStaffKeepTheirHomeWhenNewHomesAppearUnlessTheyMoveToOne() {
        let old = town()
        for number in 0..<40 {
            let before = CityStaffHomes.home(staffKey: "2.\(number)", monthlyWage: 3000, homes: old)?.placeID
            let after = CityStaffHomes.home(staffKey: "2.\(number)", monthlyWage: 3000, homes: old + [home("new", distance: 50)])?.placeID
            XCTAssertTrue(after == before || after == "new")
        }
    }

    func testLifeStagesFollowSchoolsRentAndNoise() {
        let plain = CityResidents.shares(PeopleSurroundings(area: .suburbs))
        XCTAssertEqual(plain.values.reduce(0, +), 1, accuracy: 0.000001)
        XCTAssertGreaterThan(CityResidents.shares(PeopleSurroundings(area: .suburbs, schoolDistance: 100))[.family]!, plain[.family]!)
        XCTAssertGreaterThan(CityResidents.shares(PeopleSurroundings(area: .suburbs, rentLevel: 0.7))[.student]!, plain[.student]!)
        XCTAssertLessThan(CityResidents.shares(PeopleSurroundings(area: .suburbs, noisy: true))[.older]!, plain[.older]!)
        XCTAssertGreaterThan(CityResidents.shares(PeopleSurroundings(area: .suburbs, busyness: 0.5))[.older]!, plain[.older]!)
        let demand = CityResidents.demand([home("a", school: 100)])
        XCTAssertEqual(demand.first?.stage, .family)
        XCTAssertEqual(demand.map(\.share).reduce(0, +), 1, accuracy: 0.000001)
    }

    func testTenantsDifferInRentWearComplaintsAndStay() throws {
        let around = PeopleSurroundings(area: .riverside)
        let offers = CityTenants.offers(unitID: "u1", month: 3, fairMonthlyRent: 1000, surroundings: around, names: names)
        XCTAssertEqual(offers.count, 3)
        XCTAssertEqual(Set(offers.map(\.kind.id)).count, 3)
        XCTAssertEqual(offers, CityTenants.offers(unitID: "u1", month: 3, fairMonthlyRent: 1000, surroundings: around, names: names))
        let family = try XCTUnwrap(tuning.tenantKind("family")), band = try XCTUnwrap(tuning.tenantKind("band"))
        XCTAssertGreaterThan(band.rentPercent, family.rentPercent)
        XCTAssertGreaterThan(band.wearPerWeek, family.wearPerWeek)
        XCTAssertGreaterThan(band.complaintsPerYear, family.complaintsPerYear)
        XCTAssertLessThan(band.stayMonths[1], family.stayMonths[1])
        let first = offers[0]
        XCTAssertTrue(first.stayMonths >= first.kind.stayMonths[0] && first.stayMonths <= first.kind.stayMonths[1])
        XCTAssertFalse(CityTenants.month(first, monthsStayed: 0).leaving)
        XCTAssertTrue(CityTenants.month(first, monthsStayed: first.stayMonths).leaving)
        for stage in CityLifeStage.allCases { XCTAssertFalse(tuning.stage(stage).home.isEmpty) }
        for reason in CityPersonReason.allCases { XCTAssertNotEqual(tuning.text(reason), reason.rawValue) }
    }
}
