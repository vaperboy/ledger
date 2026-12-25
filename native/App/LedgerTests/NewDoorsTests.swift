import XCTest
import GameCore
import Finance
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class NewDoorsTests: XCTestCase {
    private func makeStore() async -> GameStore {
        let store = GameStore()
        _ = await store.newGame(name: "Doors", countryCode: "UK")
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in Payments.playerReceives(&s, 2_000_000_000, label: "Test funds") }
        }
        return store
    }

    private func sent(_ request: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
    }

    func testARatingReachesThePlayerAgency() async throws {
        let (service, transport) = FeedbackFixtures.service { _ in (Data(#"{"stars":4,"repeated":false}"#.utf8), 200) }
        try await service.rateAgency(orderID: "order-1", stars: 4)
        let request = try XCTUnwrap(transport.requests.last)
        XCTAssertEqual(request.url?.lastPathComponent, "agency_rate")
        XCTAssertEqual(sent(request)["p_order"] as? String, "order-1")
        XCTAssertEqual(sent(request)["p_stars"] as? Int, 4)
    }

    func testALeasedMachineIsListedAndCanBeBoughtOut() async throws {
        let store = await makeStore()
        let ref = AssetRef(kind: .equipment, id: 9_001)
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in
                try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, detail: [
                    "leaseMonthly": .number(1_000), "leaseEndWeek": .number(Double(s.week + 100)), "leasePrice": .number(40_000), "leaseName": .string("Oven")]))
            }
        }
        let listed = TradeLeasedMachinesSummary.make(try XCTUnwrap(store.engine)).machines
        XCTAssertEqual(listed.map(\.name), ["Oven"])
        XCTAssertEqual(listed.first?.buyout, 10_000)
        XCTAssertEqual(store.act { (e: inout GameEngine) -> Bool in e.buyOutLeasedMachine(ref) }, true)
        XCTAssertTrue(TradeLeasedMachinesSummary.make(try XCTUnwrap(store.engine)).machines.isEmpty)
    }

    func testALeasedMachineCanBeGivenBack() async throws {
        let store = await makeStore()
        let ref = AssetRef(kind: .vehicle, id: 9_002)
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in
                try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, detail: ["leaseMonthly": .number(500), "leasePrice": .number(20_000)]))
            }
        }
        XCTAssertEqual(store.act { (e: inout GameEngine) -> Bool in e.giveBackLeasedMachine(ref) }, true)
        XCTAssertNil(store.engine?.state.holdings.record(ref))
    }

    func testTheSellPageShowsLeasedMachines() async throws {
        let store = await makeStore()
        XCTAssertTrue(TradeLeasedMachinesSummary.make(try XCTUnwrap(store.engine)).machines.isEmpty)
        let ref = AssetRef(kind: .equipment, id: 9_003)
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in
                try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, detail: ["leaseMonthly": .number(900), "leasePrice": .number(30_000), "leaseEndWeek": .number(Double(s.week + 10)), "leaseName": .string("Press")]))
            }
        }
        let row = try XCTUnwrap(TradeLeasedMachinesSummary.make(try XCTUnwrap(store.engine)).machines.first)
        XCTAssertEqual(row.monthly, 900)
        XCTAssertEqual(row.weeksLeft, 10)
        XCTAssertEqual(row.returnFee, 2_700)
    }

    func testTheDayReportOffersToDoubleTheGrant() async throws {
        let store = await makeStore()
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in Payments.playerReceives(&s, 5_000, label: "Job centre: first hire") }
        }
        let engine = try XCTUnwrap(store.engine)
        XCTAssertEqual(AdRewards.grantCash(engine.state, doubledThrough: nil), 5_000)
        XCTAssertGreaterThan(AdRewards.doubleExtra(engine.state, currency: engine.homeCurrency, doubledThrough: nil), 0)
        XCTAssertEqual(AdRewards.doubleExtra(engine.state, currency: engine.homeCurrency, doubledThrough: engine.state.week), 0)
    }

    func testAJointBuildCanCollectFromFriendsWithoutABuilder() async throws {
        let reply = #"{"id":"v1","placeID":"NO.oslo.1","address":"Main 1","kind":"office","floors":3,"status":"open","cost":100,"builderFee":0,"loan":100,"landValue":50,"role":"owner","builderSigned":false,"lenderSigned":false,"fundingID":"f1"}"#
        let (service, transport) = FeedbackFixtures.service { _ in (Data(reply.utf8), 200) }
        let made = try await service.ventureFund(place: "NO.oslo.1", kind: "office", floors: 3, builder: nil, audience: "friends")
        let request = try XCTUnwrap(transport.requests.last)
        XCTAssertEqual(request.url?.lastPathComponent, "venture_fund")
        XCTAssertEqual(sent(request)["p_audience"] as? String, "friends")
        XCTAssertNil(sent(request)["p_builder"])
        XCTAssertEqual(made.fundingID, "f1")
    }

    func testAStoreKnowsWhatPlaceItNeedsOnTheMap() async throws {
        let store = GameStore()
        store.engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
        let company = try XCTUnwrap(store.engine?.state.companies.first)
        let need = try XCTUnwrap(store.cityNeed(companyID: company.id))
        XCTAssertEqual(need.companyID, company.id)
        XCTAssertEqual(need.cityID, company.cityID)
        XCTAssertNotNil(need.use)
    }

    func testSponsorshipsGivenAndReceivedAreRead() async throws {
        let reply = #"{"given":[{"id":"a","owner":"u2","company":"Bakery","amount":500,"at":"2026-12-01T10:00:00+00:00"}],"received":[{"id":"b","sponsor":"Ann","company":"Cafe","companyKey":"own.1","amount":900,"at":"2026-12-02T10:00:00+00:00"}]}"#
        let (service, _) = FeedbackFixtures.service { _ in (Data(reply.utf8), 200) }
        let read = try await service.sponsorships()
        XCTAssertEqual(read.given.map(\.company), ["Bakery"])
        XCTAssertNil(read.given.first?.sponsor)
        XCTAssertEqual(read.received.first?.sponsor, "Ann")
    }

    func testALuxuryHomeLetOnAirStayIsThere() async throws {
        let store = await makeStore()
        store.act { (e: inout GameEngine) in e.update { s, _, _ in _ = Luxury.buy(&s, itemID: "h3") } }
        let home = try XCTUnwrap(AirStayLettingsSummary.make(try XCTUnwrap(store.engine)).homes.first)
        XCTAssertFalse(home.isLet)
        store.act { (e: inout GameEngine) in _ = e.letHome(home.id, monthlyRent: 0) }
        let let_ = try XCTUnwrap(AirStayLettingsSummary.make(try XCTUnwrap(store.engine)).homes.first)
        guard case .luxuryRented = let_.letting else { return XCTFail("not let") }
        store.act { (e: inout GameEngine) in _ = e.stopLettingHome(home.id) }
        XCTAssertEqual(AirStayLettingsSummary.make(try XCTUnwrap(store.engine)).homes.first?.isLet, false)
    }
}
