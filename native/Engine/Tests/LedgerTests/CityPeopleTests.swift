import XCTest
import GameCore
import Countries
import Property
@testable import Businesses
@testable import Employees
@testable import Simulation

final class CityPeopleTests: XCTestCase {
    private let names = PeopleNames(first: ["Ada", "Bo", "Cai", "Dina", "Eli"], last: ["Haug", "Lie", "Moe", "Ruud", "Vik"])
    private let tuning = PeopleTuning.bundled

    private func home(_ id: String, residents: Int = 40, distance: Int = 100, rent: Double = 500, area: CityArea = .suburbs,
                      school: Int? = nil, noisy: Bool = false, level: Double = 1) -> PeopleHome {
        PeopleHome(placeID: id, residents: residents, rentPerPerson: rent, distance: distance,
                   surroundings: PeopleSurroundings(area: area, schoolDistance: school, rentLevel: level, noisy: noisy))
    }

    private func town() -> [PeopleHome] { (0..<30).map { home("NO.oslo.\($0)", distance: 60 + $0 * 20) } }

    private func shop(_ id: String = "shop", pull: Double = 1, price: Double = 1, quality: Double = 70, wait: Double = 0, open: Bool = true, distance: Int = 100,
                      draws: [CityPersonReason: Double] = [:], word: Double = 0.4) -> PeopleShop {
        PeopleShop(placeID: id, name: id, trade: "cafe", distance: distance, pull: pull, draws: draws, priceLevel: price, quality: quality, waitShare: wait, word: word, open: open)
    }

    private func around(_ shops: [PeopleShop]) -> [PeopleCatchment] { town().map { PeopleCatchment(home: $0, shops: shops) } }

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
        let shops = [shop("near", distance: 40), shop("cheap", price: 0.7, distance: 400, draws: [.cheapest: 1.1])]
        var reasons = Set<CityPersonReason>()
        for person in people {
            let day = CityShopping.day(person, workplaces: work, shops: shops)
            XCTAssertEqual(day, CityShopping.day(person, workplaces: work, shops: shops.reversed()))
            XCTAssertFalse(day.job.isEmpty)
            XCTAssertEqual(day.shopping.count, 1)
            reasons.insert(day.shopping[0].reason)
        }
        XCTAssertEqual(reasons, [.closest, .cheapest])
        XCTAssertEqual(CityShopping.day(people[0], workplaces: [], shops: [shop()]).shopping[0].reason, .onlyOne)
    }

    func testRegularsOfCompetingShopsAddUpToTheirFootfallShare() {
        let strong = shop("a", pull: 1.2), weak = shop("b", pull: 0.6)
        let everyone = CityShopping.regulars(of: "a", catchments: around([strong]), names: names).count
        let first = CityShopping.regulars(of: "a", catchments: around([strong, weak]), names: names).count
        let second = CityShopping.regulars(of: "b", catchments: around([strong, weak]), names: names).count
        XCTAssertGreaterThan(everyone, 100)
        XCTAssertEqual(first + second, everyone)
        XCTAssertEqual(Double(first) / Double(everyone), CityShopping.chance(of: "a", among: [strong, weak]), accuracy: 0.08)
    }

    func testRegularsLeaveForTheRealCause() {
        let good = CityShopping.regulars(of: "shop", catchments: around([shop()]), names: names)
        XCTAssertGreaterThan(good.count, 0)
        XCTAssertGreaterThan(good.friends, 0)
        XCTAssertEqual(good.lostCount, 0)
        XCTAssertEqual(good, CityShopping.regulars(of: "shop", catchments: around([shop()]).reversed(), names: names))
        XCTAssertEqual(CityShopping.regulars(of: "shop", catchments: around([shop(word: 0)]), names: names).friends, 0)
        let cases: [(PeopleShop, CityPersonReason)] = [(shop(wait: 0.9), .queue), (shop(price: 1.8), .price), (shop(quality: 5), .quality), (shop(open: false), .closed)]
        for (bad, reason) in cases {
            let read = CityShopping.regulars(of: "shop", catchments: around([bad]), names: names)
            XCTAssertEqual(read.count, 0, reason.rawValue)
            XCTAssertEqual(read.friends, 0)
            XCTAssertEqual(read.lost, [reason: good.count])
        }
    }

    private func cafe() throws -> (engine: GameEngine, company: Int, place: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        return (e, id, try XCTUnwrap(e.state.cityPlaceID(of: record.ref)))
    }

    func testACafeHasItsRegularsBeforeTheMapWasEverOpened() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        XCTAssertNil(e.state.cityPlaceID(of: record.ref))
        var seen = e
        seen.settleCity()
        XCTAssertEqual(e.cityShopRegulars(companyID: id), try XCTUnwrap(seen.cityShopRegulars(companyID: id)))
    }

    private func employ(_ e: inout GameEngine, _ company: Int) {
        e.update { s, data, _ in
            let person = Hiring.generateCandidate(role: "barista", company: s.company(company), tier: "mid", state: &s, data: data)
            s.people[person.id] = person
            var member = StaffMember(raw: [:])
            member.id = person.id
            member.role = "barista"
            member.monthlyWage = person.askingMonthlyWage
            member.hiredWeek = s.week
            s.hireStaff(member, intoBusiness: company)
        }
    }

    private func refresh(_ e: inout GameEngine) {
        let seen = e
        e.update { s, d, _ in s.refreshCityFootfall(companies: Array(s.companies.indices), data: d, engine: seen) }
    }

    func testTheCardAndTheRegularsComeFromTheSameFootfallAsSales() throws {
        var game = try cafe()
        refresh(&game.engine)
        let company = try XCTUnwrap(game.engine.state.company(game.company))
        let town = try XCTUnwrap(GameState.cityKey(ofPlace: game.place))
        let view = try XCTUnwrap(game.engine.state.cityTownView(town, data: game.engine.data, engine: game.engine))
        let mine = try XCTUnwrap(view.shops(state: game.engine.state, data: game.engine.data).first { $0.placeID == game.place })
        XCTAssertEqual(mine.pull, company.value(CompanyKey.cityFootfall).double, accuracy: 0.001)
        XCTAssertEqual(mine.word, Satisfaction.word(company, try XCTUnwrap(game.engine.data.catalog["cafe"])), accuracy: 0.000001)
        let read = try XCTUnwrap(game.engine.cityShopRegulars(companyID: game.company))
        XCTAssertGreaterThan(read.count + read.lostCount, 0)
        for regular in read.shown.prefix(3) {
            let card = try XCTUnwrap(game.engine.cityPersonCard(personID: regular.id))
            XCTAssertEqual(card.person, regular.person)
            XCTAssertFalse(card.homeAddress.isEmpty)
            XCTAssertTrue(card.shopping.contains { $0.shop.companyID == game.company }, regular.id)
            XCTAssertTrue(card.shopping.contains { $0.shop.placeID == game.place }, regular.id)
        }
        for lost in read.shownLost.prefix(3) {
            let card = try XCTUnwrap(game.engine.cityPersonCard(personID: lost.id))
            XCTAssertFalse(card.shopping.contains { $0.shop.placeID == game.place }, lost.id)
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

    func testAnApplicantCanBeOfferedAFlatAsPartOfThePay() throws {
        var game = try cafe()
        let company = try XCTUnwrap(game.engine.state.company(game.company))
        let map = try XCTUnwrap(game.engine.cityMap(cityID: company.cityID))
        let near = map.neighbourhood()
        let house = try XCTUnwrap(map.free().filter { $0.place.kind == .house }
            .min { near.distance($0.id, game.place) ?? .max < near.distance($1.id, game.place) ?? .max })
        game.engine.update { s, d, _ in
            _ = Hiring.generateCandidate(role: "barista", company: company, faces: false, state: &s, data: d)
        }
        let person = try XCTUnwrap(game.engine.state.people.values.filter { $0.employerID == 0 && $0.role == "barista" }.max { $0.id < $1.id })
        XCTAssertTrue(try XCTUnwrap(game.engine.cityHireFlats(companyID: game.company, personID: person.id)).offers.isEmpty)
        XCTAssertNotNil(game.engine.adoptCityDeed(CityDeed(placeID: house.id, countryCode: map.countryCode, cityID: company.cityID, tenure: .own, price: house.price)))
        let flat = try XCTUnwrap(game.engine.cityHireFlats(companyID: game.company, personID: person.id)?.offers.first)
        XCTAssertEqual(flat.placeID, house.id)
        XCTAssertGreaterThan(flat.savedPercent, 0)
        let plain = Hiring.Terms()
        let offered = game.engine.hireTerms(plain, withFlat: flat.placeID, companyID: game.company, personID: person.id)
        XCTAssertEqual(offered.staffFlat, house.id)
        let before = try XCTUnwrap(game.engine.hearTheirAsk(post: .worker(role: "barista"), companyID: game.company, personID: person.id, terms: plain))
        let after = try XCTUnwrap(game.engine.hearTheirAsk(post: .worker(role: "barista"), companyID: game.company, personID: person.id, terms: offered))
        XCTAssertLessThan(after, before)
        XCTAssertEqual(game.engine.hireOffer(post: .worker(role: "barista"), companyID: game.company, personID: person.id, monthlyWage: before, terms: offered), .hired)
        let index = try XCTUnwrap(game.engine.state.companyIndex(game.company))
        XCTAssertEqual(game.engine.state[staffAt: index].first { $0.id == person.id }?.staffFlat, house.id)
    }

    func testWaitingAWeekBringsANoteWithTheNewWageAndTheHistoryKeepsTheWeeks() throws {
        var game = try cafe()
        let company = try XCTUnwrap(game.engine.state.company(game.company))
        let town = JobMarket.townKey(company)
        game.engine.rememberCityJobMarket(town, factors: ["barista": 1.05])
        game.engine.update { s, _, _ in s.week += 1 }
        game.engine.rememberCityJobMarket(town, factors: ["barista": 1.1])
        let history = game.engine.cityWageHistory(companyID: game.company, role: "barista", wage: 33_000)
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history[0].wage, 33_000 / 1.1 * 1.05, accuracy: 1)
        XCTAssertEqual(history[1].wage, 33_000, accuracy: 0.001)
        XCTAssertTrue(game.engine.waitAWeekToHire(companyID: game.company, role: "barista"))
        XCTAssertFalse(game.engine.waitAWeekToHire(companyID: game.company, role: "barista"))
        XCTAssertTrue(game.engine.waitsToHire(companyID: game.company, role: "barista"))
        for _ in 0..<8 { _ = game.engine.nextDay() }
        XCTAssertFalse(game.engine.waitsToHire(companyID: game.company, role: "barista"))
        XCTAssertTrue(game.engine.state.messages.contains { $0.title.hasPrefix("A week has passed") })
    }

    func testRegularsHaveVisitsFriendsByNameAndCountDaysSinceTheyStopped() throws {
        var game = try cafe()
        refresh(&game.engine)
        let read = try XCTUnwrap(game.engine.cityShopRegulars(companyID: game.company))
        XCTAssertTrue(read.shown.allSatisfy { (2...5).contains($0.visits) })
        XCTAssertTrue(read.shown.allSatisfy { $0.broughtFriend == !$0.friendNames.isEmpty })
        game.engine.noteRegularVisits(companyID: game.company)
        game.engine.update { s, _, _ in s.week += 1 }
        game.engine.noteRegularVisits(companyID: game.company)
        for lost in read.shownLost {
            XCTAssertEqual(game.engine.daysSinceVisit(companyID: game.company, personID: lost.id), 7)
        }
        XCTAssertNil(game.engine.daysSinceVisit(companyID: game.company, personID: read.shown.first?.id ?? "none"))
    }

    func testTalkingToATenantBringsSixQuietMonthsAndLateRentFollowsTheKind() throws {
        let band = try XCTUnwrap(PeopleTuning.bundled.tenantKind("band"))
        let couple = try XCTUnwrap(PeopleTuning.bundled.tenantKind("couple"))
        XCTAssertFalse((1...24).contains { CityTenants.paysLate(couple, key: "k", monthsStayed: $0) })
        XCTAssertTrue((1...48).contains { CityTenants.paysLate(band, key: "k", monthsStayed: $0) })
        XCTAssertFalse((4...9).contains { CityTenants.complains(band, key: "k", monthsStayed: $0, talkedMonth: 3) })
        XCTAssertTrue((10...60).contains { CityTenants.complains(band, key: "k", monthsStayed: $0, talkedMonth: 3) })
        XCTAssertFalse(band.complaintWords.isEmpty)
    }

    func testPlacesNearHomesAreFreeEasierToStaffAndCloserThanTheOneYouLookAt() throws {
        var game = try cafe()
        let company = try XCTUnwrap(game.engine.state.company(game.company))
        let map = try XCTUnwrap(game.engine.cityMap(cityID: company.cityID))
        let near = map.neighbourhood()
        let far = try XCTUnwrap(map.free().filter { $0.place.floorM2 > 0 }
            .max { (near.metres($0.id, game.place) ?? 0, $0.id) < (near.metres($1.id, game.place) ?? 0, $1.id) })
        let minutes = try XCTUnwrap(game.engine.cityStaffing(placeID: far.id)).minutes
        for found in game.engine.cityPlacesNearHomes(like: far.id) {
            XCTAssertLessThan(found.minutes, minutes)
            XCTAssertEqual(game.engine.cityStaffing(placeID: found.placeID)?.hard, false)
            XCTAssertEqual(map.place(found.placeID)?.status, .free)
        }
    }

    func testStaffHomesMoveTheQuitChanceAndThePayAskAndAStaffFlatHelps() throws {
        var game = try cafe()
        employ(&game.engine, game.company)
        refresh(&game.engine)
        let i = try XCTUnwrap(game.engine.state.companyIndex(game.company))
        let rows = game.engine.cityStaffHomeRows(companyID: game.company)
        XCTAssertFalse(rows.isEmpty)
        XCTAssertEqual(rows.count, game.engine.state[staffAt: i].count)
        for row in rows {
            let member = try XCTUnwrap(game.engine.state[staffAt: i].first { $0.id == row.staffID })
            XCTAssertEqual(member.homeAsk, Double(row.home.askPercent) / 100, accuracy: 0.0001)
            XCTAssertEqual(member.looksForCloserJob, row.home.looksElsewhere)
        }
        var member = try XCTUnwrap(game.engine.state[staffAt: i].first)
        let person = try XCTUnwrap(game.engine.state.people[member.id])
        func odds(_ m: StaffMember) -> Double {
            StaffWeek.quitOdds(family: "venue", tradeID: "cafe", staff: m, person: person, payGap: 0, tenure: 60, week: 80, hasHRManager: false, hasTeamLead: false)
        }
        member.homeAsk = 0
        member.looksForCloserJob = false
        let settled = odds(member)
        member.homeAsk = 0.12
        XCTAssertEqual(odds(member), settled, accuracy: 0.000001)
        member.looksForCloserJob = true
        XCTAssertGreaterThan(odds(member), settled)
        let company = try XCTUnwrap(game.engine.state.company(game.company))
        member.set("askW", 0)
        member.set("lr", 80)
        XCTAssertNil(company.managerID)
        XCTAssertEqual(StaffTalks.nextTalk(member, person, company: company, gap: 0, tenure: 60, week: 80, salesRoles: []), .payAsk(staffID: member.id))
        member.homeAsk = 0
        XCTAssertNotEqual(StaffTalks.nextTalk(member, person, company: company, gap: 0, tenure: 60, week: 80, salesRoles: []), .payAsk(staffID: member.id))

        let map = try XCTUnwrap(game.engine.cityMap(cityID: company.cityID))
        let near = map.neighbourhood()
        let house = try XCTUnwrap(map.free().filter { $0.place.kind == .house }
            .min { near.distance($0.id, game.place) ?? .max < near.distance($1.id, game.place) ?? .max })
        XCTAssertFalse(game.engine.setStaffFlat(companyID: game.company, staffID: member.id, placeID: house.id))
        XCTAssertNotNil(game.engine.adoptCityDeed(CityDeed(placeID: house.id, countryCode: map.countryCode, cityID: company.cityID, tenure: .own, price: house.price)))
        XCTAssertTrue(game.engine.setStaffFlat(companyID: game.company, staffID: member.id, placeID: house.id))
        XCTAssertEqual(game.engine.state[staffAt: i].first { $0.id == member.id }?.staffFlat, house.id)
        let flat = try XCTUnwrap(game.engine.cityStaffHomeRows(companyID: game.company).first { $0.staffID == member.id })
        XCTAssertTrue(flat.home.staffFlat)
        XCTAssertEqual(flat.home.placeID, house.id)
        XCTAssertEqual(flat.home.rent, 0)
        XCTAssertTrue(game.engine.setStaffFlat(companyID: game.company, staffID: member.id, placeID: nil))
    }

    func testAChosenTenantChangesRentAndWearAndLeavesAndOldSavesLoad() throws {
        let old = try JSONDecoder().decode(TownTenancy.self, from: Data(#"{"rentPerUnitMonthly":500,"occupancy":0.5,"marketTerms":2}"#.utf8))
        XCTAssertNil(old.lodger)
        var e = try BuildTestSupport.engine()
        let ref = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 3)
        _ = try e.setTownRent(building: ref).get()
        BuildTestSupport.week(&e, count: 12)
        let offers = e.cityTenantOffers(building: ref)
        XCTAssertEqual(offers.count, 3)
        let offer = offers[0]
        let plain = try XCTUnwrap(e.state.building(ref))
        XCTAssertTrue(e.chooseCityTenant(building: ref, offerID: offer.id))
        XCTAssertFalse(e.chooseCityTenant(building: ref, offerID: offers[1].id))
        XCTAssertEqual(e.cityTenant(building: ref)?.kind, offer.kind.id)
        let let_ = try XCTUnwrap(e.state.building(ref))
        func income(_ b: Building) -> Double {
            guard case .receive(let amount, _)? = TownTenants.monthlyRent(b).first else { return 0 }
            return amount
        }
        XCTAssertEqual(income(let_), income(plain) * Double(offer.kind.rentPercent) / 100, accuracy: 0.01)
        XCTAssertEqual(TownTenants.weekly(let_, districtIndex: 1).condition, max(0, let_.condition - offer.kind.wearPerWeek), accuracy: 0.000001)
        e.update { s, _, _ in s.week += offer.stayMonths * 52 / 12 + 2 }
        let rules = BuildRules(state: e.state, data: e.data)
        e.update { s, _, _ in rules.runBuildingsMonthly(&s) }
        XCTAssertNil(e.cityTenant(building: ref))
        XCTAssertFalse(e.endCityTenant(building: ref))
    }
}
