import XCTest
import Simulation
import Businesses
@testable import Property

final class CityServicesTests: XCTestCase {
    func testAJobCarriesThePostersName() throws {
        let json = #"{"id":"a","placeID":"p","address":"1 Mill Street","area":0,"x":0,"y":0,"kind":"burstPipe","stage":"advertised","government":false,"market":2000,"trades":["plumbing"],"openedAt":0,"expiresAt":10,"poster":"Ingrid Berg"}"#
        let job = try JSONDecoder().decode(CityServiceJob.self, from: Data(json.utf8))
        XCTAssertEqual(job.poster, "Ingrid Berg")
        XCTAssertEqual(job.market(for: "plumbing"), 2000)
        XCTAssertFalse(job.freeToPost)
    }

    func testAJobKnowsTheTradePriceAndWhenNobodyCanCome() throws {
        let json = #"{"id":"a","placeID":"p","address":"1 Mill Street","area":0,"x":0,"y":0,"kind":"deadLights","stage":"waiting","government":true,"market":2200,"trades":["electrician","handy"],"openedAt":0,"expiresAt":10,"tradeMarkets":{"electrician":2200,"handy":950},"nobody":true}"#
        let job = try JSONDecoder().decode(CityServiceJob.self, from: Data(json.utf8))
        XCTAssertEqual(job.market(for: "handy"), 950)
        XCTAssertEqual(job.market(for: nil), 2200)
        XCTAssertTrue(job.freeToPost)
    }

    private let tuning = CityServicesTuning.bundled

    private func mark(_ kind: String = "burstPipe", opened: Int = 100) -> CityJobMark {
        CityJobMark(id: "p#1", placeID: "p", kind: kind, openedHour: opened, dueHour: opened + tuning.jobs.offerWaitHours)
    }

    private func plumber(owner: String = "b", distance: Int = 5, hours: Double = 40, weekly: Double = 6, done: Double = 0, ask: Int = 100) -> CityJobProvider {
        CityJobProvider(companyID: 7, ownerID: owner, trade: "plumber", distanceSteps: distance, freeHours: hours, weeklyJobs: weekly,
                        cityJobsThisWeek: done, marketPrice: 210, askPercent: ask)
    }

    private func refusal(_ result: Result<CityJobDeal, CityJobRefusal>) -> CityJobRefusal? {
        if case .failure(let why) = result { return why }
        return nil
    }

    func testEveryJobUsesAnExistingTradeItem() {
        for kind in tuning.jobs.kinds {
            XCTAssertFalse(kind.trades.isEmpty)
            for entry in kind.trades {
                let found = JobContracts.spec(trade: entry.trade, itemName: entry.item) != nil
                    || AppointmentServices.spec(trade: entry.trade, itemName: entry.item) != nil
                XCTAssertTrue(found, "\(entry.trade) \(entry.item)")
            }
        }
    }

    func testMarksAreDeterministicAndFollowNeed() {
        let good = (0..<600).map { CityJobBuilding(placeID: "g\($0)", ownerID: "a", floors: 2) }
        let worn = good.map { CityJobBuilding(placeID: $0.placeID, ownerID: "a", floors: 2, condition: 20) }
        let first = CityServiceJobs.newMarks(seed: 5, period: 9, buildings: good, open: [])
        XCTAssertEqual(first, CityServiceJobs.newMarks(seed: 5, period: 9, buildings: good, open: []))
        XCTAssertGreaterThan(CityServiceJobs.newMarks(seed: 5, period: 9, buildings: worn, open: []).count, first.count)
        XCTAssertLessThan(first.count, 30)
        XCTAssertFalse(first.contains { $0.kind == "brokenLift" })
    }

    func testOneOpenMarkAndCooldown() {
        let all = (0..<400).map { CityJobBuilding(placeID: "g\($0)", ownerID: "a", floors: 6, condition: 0) }
        let first = CityServiceJobs.newMarks(seed: 5, period: 9, buildings: all, open: [])
        XCTAssertFalse(first.isEmpty)
        XCTAssertTrue(Set(CityServiceJobs.newMarks(seed: 5, period: 9, buildings: all, open: first).map(\.placeID)).isDisjoint(with: first.map(\.placeID)))
        let recent = all.map { CityJobBuilding(placeID: $0.placeID, ownerID: "a", floors: 6, condition: 0, lastMarkPeriod: 8) }
        XCTAssertTrue(CityServiceJobs.newMarks(seed: 5, period: 9, buildings: recent, open: []).isEmpty)
    }

    func testPriceIsHeldNearTheMarket() throws {
        let deal = try CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(ask: 900), payer: CityJobPayer(ceilingPercent: 115), hour: 101).get()
        XCTAssertEqual(deal.price, 242)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(ask: 110), payer: CityJobPayer(), hour: 101)), .priceTooHigh)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(), payer: CityJobPayer(cash: 100), hour: 101)), .ownerCannotPay)
    }

    func testCityJobsReplaceOrdinaryDemandAndNeverAddToIt() throws {
        let deal = try CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(), payer: CityJobPayer(), hour: 101).get()
        XCTAssertEqual(deal.displacedJobs * 210, deal.price, accuracy: 0.001)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(done: 3), payer: CityJobPayer(), hour: 101)), .noDemand)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(weekly: 0), payer: CityJobPayer(), hour: 101)), .noDemand)
    }

    func testTwoAccountsCannotFarmEachOther() {
        let paid = CityJobPayer(paidToThisProviderOwnerThisWeek: tuning.jobs.pairPaidPerWeek)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(), payer: paid, hour: 101)), .pairLimit)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(), payer: CityJobPayer(), hour: 101,
                                                     links: CityOwnerLinks(groups: [["a", "b"]]))), .linkedAccounts)
    }

    func testOwnBuildingPaysNothing() throws {
        let deal = try CityServiceJobs.quote(mark(), ownerID: "b", provider: plumber(), payer: CityJobPayer(), hour: 101).get()
        XCTAssertEqual(deal.price, 0)
        XCTAssertEqual(deal.displacedJobs, 0)
        XCTAssertTrue(deal.ownBuilding)
    }

    func testTravelTimeAndDeadline() {
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(distance: 2500), payer: CityJobPayer(), hour: 101)), .tooLate)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(), payer: CityJobPayer(), hour: 172)), .tooLate)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark(), ownerID: "a", provider: plumber(hours: 2), payer: CityJobPayer(), hour: 101)), .noTime)
        XCTAssertEqual(refusal(CityServiceJobs.quote(mark("deadLights"), ownerID: "a", provider: plumber(), payer: CityJobPayer(), hour: 101)), .wrongTrade)
    }

    func testNobodyComingWearsTheBuilding() {
        let job = mark()
        XCTAssertTrue(CityServiceJobs.expired([job], hour: job.dueHour - 1).isEmpty)
        XCTAssertEqual(CityServiceJobs.expired([job], hour: job.dueHour), [job])
        XCTAssertEqual(CityServiceJobs.wear(job, hour: 123), 0)
        XCTAssertEqual(CityServiceJobs.wear(job, hour: 124), 2)
        XCTAssertEqual(CityServiceJobs.wear(job, hour: 1000), 6)
        XCTAssertEqual(CityServiceJobs.conditionWaiting(job, condition: 90, from: 100, to: 1000), 84)
        XCTAssertEqual(CityServiceJobs.conditionWaiting(job, condition: 1, from: 100, to: 1000), 0)
        XCTAssertEqual(CityServiceJobs.advertFee(market: 210), 11)
    }

    private func customers(_ company: Int, _ count: Int, street: String = "0:High Street") -> [CityServiceCustomer] {
        (0..<count).map { CityServiceCustomer(companyID: company, trade: "cleaning", street: street, placeID: "\(company).\(street).\($0)") }
    }

    func testStreetsAreWonAndDensityCheapensVisits() {
        XCTAssertEqual(CityServiceAreas.street(address: "High Street 27", area: .centre), "0:High Street")
        XCTAssertEqual(CityServiceAreas.street(address: "12 Rue Neuve", area: .oldTown), "1:Rue Neuve")
        let holds = CityServiceAreas.holds(customers(1, 4) + customers(2, 2) + customers(2, 2, street: "0:Low Road"))
        XCTAssertEqual(holds.map(\.companyID), [1])
        XCTAssertEqual(holds.first?.travelPercent, 76)
        XCTAssertTrue(CityServiceAreas.holds(customers(1, 3) + customers(2, 3)).isEmpty)
        XCTAssertEqual(CityServiceAreas.travelPercent(customersOnStreet: 1), 100)
        XCTAssertEqual(CityServiceAreas.travelPercent(customersOnStreet: 40), tuning.areas.densityFloorPercent)
        XCTAssertEqual(CityServiceAreas.companyTravelPercent(1, trade: "cleaning", customers: customers(1, 4)), 76)
    }

    private func sale(_ agent: Int, _ place: String, week: Int = 10, buyer: String = "c") -> CityAgentDeal {
        CityAgentDeal(agentCompanyID: agent, agentOwnerID: "agent\(agent)", sellerOwnerID: "s", buyerOwnerID: buyer, placeID: place, area: .centre, week: week)
    }

    func testReputationCountsOnlyRealDeals() {
        let deals = [sale(1, "x"), sale(1, "y"), sale(1, "x", week: 12), sale(1, "z", buyer: "agent1"), sale(1, "old", week: -40)]
        XCTAssertEqual(CityEstateAgents.reputation(deals, week: 14)[1]?[.centre], 2)
    }

    func testReputationRaisesShareAndCapacityIsKept() {
        let agents = [CityAgent(companyID: 1, ownerID: "a1", weeklyCapacity: 100), CityAgent(companyID: 2, ownerID: "a2", weeklyCapacity: 100)]
        let reputation = [1: [CityArea.centre: 15]]
        XCTAssertGreaterThan(CityEstateAgents.sharePercent(1, area: .centre, agents: agents, reputation: reputation),
                             CityEstateAgents.sharePercent(2, area: .centre, agents: agents, reputation: reputation))
        let listings = (0..<100).map { CityListing(id: "l\($0)", area: .centre, ownerID: "s") }
        let found = CityEstateAgents.assign(listings, agents: agents, reputation: reputation, week: 3)
        XCTAssertGreaterThan(found.values.filter { $0 == 1 }.count, 60)
        let tight = [CityAgent(companyID: 1, ownerID: "a1", weeklyCapacity: 2)]
        XCTAssertEqual(CityEstateAgents.assign(listings, agents: tight, reputation: reputation, week: 3).count, 2)
        XCTAssertEqual(CityEstateAgents.fee(.sale, value: 1_000_000), 20_000)
        XCTAssertEqual(CityEstateAgents.fee(.letting, value: 900, askPercent: 500), 1125)
    }

    func testVansOfEveryCompanyAndCaps() {
        let trips = (0..<20).map { CityTrip(id: "t\($0)", companyID: $0 < 15 ? 1 : 2, purpose: .delivery, fromPlaceID: "a", toPlaceID: "b", startMinute: 0, minutes: 40) }
        let vans = CityStreetLife.vans(trips, owned: [1: 20, 2: 1], minute: 10)
        XCTAssertEqual(vans.filter { $0.trip.companyID == 1 }.count, tuning.streets.vansPerCompany)
        XCTAssertEqual(vans.filter { $0.trip.companyID == 2 }.count, 1)
        XCTAssertEqual(vans.first?.progressPercent, 25)
        XCTAssertTrue(CityStreetLife.vans(trips, owned: [:], minute: 10).isEmpty)
        XCTAssertTrue(CityStreetLife.vans(trips, owned: [1: 3], minute: 40).isEmpty)
    }

    func testResidentsWalkByTimeOfDay() {
        let homes = [CityStreetHomes(street: "a", residents: 50), CityStreetHomes(street: "a", residents: 50), CityStreetHomes(street: "b", residents: 0)]
        XCTAssertEqual(tuning.streets.walkPercentByHour.count, 24)
        XCTAssertEqual(CityStreetLife.walkers(homes, hour: 8), ["a": 12])
        XCTAssertEqual(CityStreetLife.walkers(homes, hour: 6), ["a": 4])
        XCTAssertTrue(CityStreetLife.walkers(homes, hour: 3).isEmpty)
    }
}
