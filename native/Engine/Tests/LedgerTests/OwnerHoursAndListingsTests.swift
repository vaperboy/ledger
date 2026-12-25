import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import PlayerMarket
@testable import Simulation

final class OwnerHoursAndListingsTests: XCTestCase {
    private func marketCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let probe) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID), let co = e.state.company(probe), let bd = e.data.catalog[co.type],
              let kind = PlaceMarket.placeKind(co, bd) else { throw SetupFailure("no cafe") }
        let rent = e.state.marketWorld.market.listings.first { l in
            guard l.kind == .buildingForRent, let ref = l.assets.first, let r = e.state.holdings.record(ref) else { return false }
            return r.detail[BuildingDetail.placeKind]?.string == kind && r.detail[BuildingDetail.country]?.string == "UK"
        }
        let record = try XCTUnwrap(rent.flatMap { l in l.assets.first.flatMap { e.state.holdings.record($0) } }, "the market has no premises for a cafe in the UK")
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: record.detail[BuildingDetail.city]?.string ?? "") else { throw SetupFailure("no cafe in the listing city") }
        return (e, id)
    }
    private func game(seed: Int = 7) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        return e
    }

    private func cafe(_ e: inout GameEngine) throws -> Int {
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        return id
    }

    func testAirStayOffersAreThePlayerMarketsBuildingsAndRentingFromThemLocksTheListing() throws {
        var (e, id) = try marketCafe()
        let offers = e.placeOffers()
        XCTAssertFalse(offers.isEmpty)
        XCTAssertTrue(offers.allSatisfy { e.state.marketWorld.market.listing($0.listingID) != nil && !$0.title.isEmpty })
        XCTAssertTrue(offers.allSatisfy { $0.cityID == e.state.company(id)?.cityID })
        XCTAssertEqual(offers.map { $0.id }, e.placeOffers().map { $0.id }, "stable")
        let pick = try XCTUnwrap(offers.first { !$0.isSale })
        let cand = try XCTUnwrap(e.placeCandidates(for: pick).first { $0.canRent })
        let listingBefore = pick.listingID
        let cash = e.state.cash
        XCTAssertEqual(e.takePlace(companyID: cand.companyID, offer: pick, buy: false, receiptCompanyID: cand.companyID).result, .ok)
        XCTAssertLessThanOrEqual(cash - e.state.cash, pick.price + 1)
        XCTAssertGreaterThan(cash - e.state.cash, 0)
        let r = try XCTUnwrap(e.rentedPlaces().first { $0.companyID == cand.companyID })
        XCTAssertEqual(r.monthlyRent, pick.price, accuracy: 0.01)
        XCTAssertFalse(e.placeOffers().contains { $0.listingID == listingBefore })
    }

    func testAListedPlaceTakenByAnOpenBusinessHasAMovingPeriod() throws {
        var (e, id) = try marketCafe()
        let next = try XCTUnwrap(e.placeOffers().first { !$0.isSale })
        let first = try XCTUnwrap(e.placeDirectory().first { o in o.fromCity && e.placeCandidates(for: o).contains { $0.companyID == id && $0.canRent } })
        XCTAssertEqual(e.takePlace(companyID: id, offer: first, buy: false, receiptCompanyID: id).result, .ok)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        let old = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        XCTAssertEqual(e.takePlace(companyID: id, offer: next, buy: false, receiptCompanyID: id).result, .ok)
        XCTAssertTrue(Stores.isMoving(e.state, businessID: id))
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, old)
        XCTAssertEqual(e.state.holdings.record(next.listing.building)?.detail[BuildingDetail.movingIn]?.bool, true)
    }

    func testAFranchiseePaysTheFranchisorsRentForAListedPlace() throws {
        var (e, id) = try marketCafe()
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].set(CompanyKey.franchisee, .object(["bld": .bool(true)])) } }
        let offer = try XCTUnwrap(e.placeOffers().first { !$0.isSale })
        let shown = try XCTUnwrap(e.placeCandidates(for: offer).first { $0.companyID == id })
        XCTAssertEqual(shown.monthlyRent, offer.price * CompanySetup.franchiseRentFactor, accuracy: 0.01)
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: false, receiptCompanyID: id).result, .ok)
        let lease = try XCTUnwrap(e.state.lease(on: offer.listing.building))
        XCTAssertEqual(lease.monthlyRent, offer.price * CompanySetup.franchiseRentFactor, accuracy: 0.01)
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
