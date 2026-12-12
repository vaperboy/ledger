import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class OwnerHoursAndListingsTests: XCTestCase {
    private func game(seed: Int = 7) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        return e
    }

    private func cafe(_ e: inout GameEngine) throws -> Int {
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        return id
    }

    func testListingsHaveOwnAddressesAndVariedPicturesThatStayWhenRented() throws {
        var e = try game()
        let id = try cafe(&e)
        let offers = e.placeOffers()
        XCTAssertGreaterThanOrEqual(offers.count, 5)
        XCTAssertEqual(Set(offers.map { $0.title }).count, offers.count, "every listing has its own name")
        XCTAssertTrue(offers.allSatisfy { !$0.title.isEmpty && $0.title != $0.listing.name && !$0.title.hasPrefix("Office") })
        XCTAssertGreaterThan(Set(offers.map { $0.photoSlot }).count, 1, "not the same picture for all")
        XCTAssertEqual(offers.map { $0.title }, e.placeOffers().map { $0.title }, "stable")
        XCTAssertEqual(offers.map { $0.photoSlot }, e.placeOffers().map { $0.photoSlot })
        let de = try GameEngine.newTestGame(countryCode: "DE", playerName: "T", seed: 7)
        var d2 = de
        d2.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        let id2 = try cafe(&d2)
        XCTAssertTrue(d2.placeOffers().contains { $0.title.contains("stra") || $0.title.contains("weg") || $0.title.contains("allee") || $0.title.contains("platz") || $0.title.hasPrefix("Unit") }, "German street style")
        _ = id2
        let pick = try XCTUnwrap(offers.first { $0.category == e.placeOffers()[0].category })
        let cand = e.placeCandidates(for: pick).first { $0.canRent }
        if let c = cand {
            XCTAssertEqual(e.takePlace(companyID: c.companyID, offer: pick, buy: false, receiptCompanyID: c.companyID).result, .ok)
            let r = try XCTUnwrap(e.rentedPlaces().first { $0.companyID == c.companyID })
            XCTAssertEqual(r.title, pick.title)
            XCTAssertEqual(r.photoSlot, pick.photoSlot, "the picture is locked to the listing")
        }
        _ = id
    }

    func testHoursFollowDemandAndStayWithinTheCap() throws {
        var e = try game()
        let a = try cafe(&e), b = try cafe(&e), c = try cafe(&e)
        e.update { s, d, _ in
            for i in s.companies.indices { s.companies[i].status = .open; s[staffAt: i] = [] }
            OwnerHours.adjustWeek(&s, data: d)
        }
        let hours = [a, b, c].map { e.state.company($0)?.ownerHours ?? -1 }
        XCTAssertTrue(hours.allSatisfy { $0 >= 0 && $0 <= 80 })
        XCTAssertLessThanOrEqual(hours.reduce(0, +), 80, "never more than 80 across the companies")
        XCTAssertGreaterThanOrEqual(hours[0], OwnerHours.floor)
    }

    func testStepOutAndInKeepsTheKeyOnlyWhenSet() throws {
        var e = try game()
        let id = try cafe(&e)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s[staffAt: i] = [] } }
        XCTAssertNil(e.state.company(id)?.raw["ownOut"], "no key until the player steps out")
        _ = e.setWorksHere(companyID: id, works: false)
        XCTAssertEqual(e.state.company(id)?.ownerHours, 0)
        e.update { s, d, _ in
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
            OwnerHours.adjustWeek(&s, data: d)
        }
        XCTAssertEqual(e.state.company(id)?.ownerHours, 0, "stays out")
        XCTAssertFalse(OwnerHours.works(try XCTUnwrap(e.state.company(id))))
        _ = e.setWorksHere(companyID: id, works: true)
        XCTAssertNil(e.state.company(id)?.raw["ownOut"])
        XCTAssertGreaterThanOrEqual(e.state.company(id)?.ownerHours ?? 0, OwnerHours.floor)
        XCTAssertTrue(OwnerHours.works(try XCTUnwrap(e.state.company(id))))
    }

    func testAManagerTakesTheOwnerOutOfTheWeek() throws {
        var e = try game()
        let id = try cafe(&e)
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s[staffAt: i] = []
            s.companies[i].ownerHours = 40
            s.companies[i].set("crew", true)
            s.appointManager(personID: 999_999, ofBusiness: s.companies[i].id, monthlyWage: 0)
            OwnerHours.adjustWeek(&s, data: d)
        }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.ownerHours, 0)
        XCTAssertFalse(OwnerHours.works(co))
        XCTAssertFalse(OwnerHours.crewRuns(co))
        XCTAssertNil(co.raw["crew"], "no stale crew mark under a manager")
    }

    func testStaffThatCoverTheDemandFreeTheOwnerAndLosingThemBringTheOwnerBack() throws {
        var e = try game()
        let id = try cafe(&e)
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog["cafe"] else { return }
            s.companies[i].status = .open
            let roles = bd.standardStaff.flatMap { Array(repeating: $0.role, count: Int($0.count) * 4) }
            s[staffAt: i] = roles.enumerated().map { (k, role) in StaffMember(raw: ["id": .number(Double(9000 + k)), "role": .string(role), "wage": .number(30000), "w0": .number(0)]) }
            OwnerHours.adjustWeek(&s, data: d)
        }
        let covered = try XCTUnwrap(e.state.company(id))
        XCTAssertTrue(OwnerHours.crewRuns(covered))
        XCTAssertEqual(covered.ownerHours, 0)
        XCTAssertFalse(OwnerHours.works(covered))
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            s[staffAt: i] = []
            OwnerHours.adjustWeek(&s, data: d)
        }
        let alone = try XCTUnwrap(e.state.company(id))
        XCTAssertTrue(OwnerHours.works(alone))
        XCTAssertGreaterThanOrEqual(alone.ownerHours, OwnerHours.floor)
        XCTAssertNil(alone.raw["crew"])
    }

    func testAShopShutWhenTheLastHandLeftReopensWithTheOwner() throws {
        var e = try game()
        let id = try cafe(&e)
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog["cafe"] else { return }
            s.companies[i].status = .open
            s[staffAt: i] = []
            s.companies[i].ownerHours = 0
            s.companies[i].set("crew", true)
            Satisfaction.closeIfNobodyWorks(&s, i, bd)
        }
        let shut = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(shut.status, .closed)
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog["cafe"] else { return }
            OwnerHours.adjustWeek(&s, data: d)
            Satisfaction.closeIfNobodyWorks(&s, i, bd)
        }
        let back = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(back.status, .open)
        XCTAssertGreaterThanOrEqual(back.ownerHours, OwnerHours.floor)
    }

    func testBurnoutStartsFromSixtyFiveHours() throws {
        var e = try game()
        let id = try cafe(&e)
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].ownerHours = 65 }
            s.rest["fat"] = .number(10)
            Luxury.ownerWeek(&s)
        }
        XCTAssertLessThanOrEqual(e.state.rest["fat"]?.double ?? 99, 10, "65 hours do not build tiredness")
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].ownerHours = 75 }
            s.rest["fat"] = .number(10)
            Luxury.ownerWeek(&s)
        }
        XCTAssertGreaterThan(e.state.rest["fat"]?.double ?? 0, 10, "75 hours do")
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].ownerHours = 75 }
            s.rest["fat"] = .number(99)
            s.rest["burnUntil"] = nil
            Luxury.ownerWeek(&s)
        }
        XCTAssertNotNil(e.state.rest["burnUntil"], "worn out: burned out")
    }
}
