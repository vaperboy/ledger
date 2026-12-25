import XCTest
import GameCore
import Finance
import Businesses
import Simulation
@testable import Ledger

private final class HomeShareFake: HomesOnlineService, @unchecked Sendable {
    var shared: [(key: String, visit: HomeVisit?)] = []
    var fails = false
    var forSale: [HomeListingRow] = []
    var rentals: [HomeRentRow] = []
    var withdrawn: [String] = []
    var leases: [HomeLeaseRow] = []
    var signed: [String] = []

    func shareHome(key: String, visit: HomeVisit?) async throws {
        if fails { throw OnlineError.offline }
        shared.append((key, visit))
    }

    func browseHomeRentals(country: String) async throws -> [HomeRentRow] { rentals }
    func myHomeRentals() async throws -> [HomeRentRow] { rentals }
    func publishHomeRental(requestID: String, offer: HomeRentOffer) async throws {
        rentals.append(HomeRentRow(id: requestID, countryCode: offer.countryCode, unitPrice: offer.monthlyRent, design: offer.design, assets: [.init(kind: "building", id: offer.buildingID)]))
    }
    func withdrawHomeRental(_ listingID: String) async throws {
        withdrawn.append(listingID)
        rentals.removeAll { $0.id == listingID }
    }

    func signHomeLease(_ listingID: String, requestID: String) async throws { signed.append(listingID) }
    func homeLeases() async throws -> [HomeLeaseRow] { leases }
    func sale(_ kind: String, _ listingID: String) async throws -> HomeSaleState { throw OnlineError.notFound }
    func sale(_ kind: String, _ listingID: String, step: HomeSaleStep) async throws {}
    func placesForSale(country: String?, kind: String) async throws -> [PlaceSaleRow] { [] }
    func myPlaceSales() async throws -> [PlaceSaleRow] { [] }
    func buyPlace(_ listingID: String, requestID: String) async throws {}
    func withdrawPlace(_ listingID: String) async throws {}
    func listPlace(requestID: String, kind: String, itemID: Int, country: String, price: Double, package: JSONValue) async throws -> String { "" }
    func repossess(requestID: String, itemID: Int, country: String, home: HomePackage?, place: JSONValue?) async throws {}
    func stateLand(country: String) async throws -> [StateLandRow] { [] }
    func sealedBid(_ placeID: String, amount: Double, requestID: String) async throws {}
    func endHomeLease(_ leaseID: String) async throws {}
    func evictHomeTenant(_ leaseID: String) async throws {}

    var flips = HomeFlipBoard(offers: [], mine: [])
    var steps: [HomeFlipStep] = []
    func homeFlips(country: String) async throws -> HomeFlipBoard { flips }
    func homeFlip(_ id: String, step: HomeFlipStep) async throws { steps.append(step) }
    func homeFlipPlans(_ id: String, contractor: HomeFlipContractor) async throws -> [HomeFlipPlan] { [] }
    func homeAtPlace(_ placeID: String) async throws -> HomeAtPlace? { nil }
    func homeFlipContractors(country: String) async throws -> [HomeFlipContractor] { [] }

    func browseHomes(country: String) async throws -> [HomeListingRow] { forSale }
    func myHomeListings() async throws -> [HomeListingRow] { [] }
    func homeTerms(buildingID: Int, design: String, country: String) async throws -> HomeTerms { throw OnlineError.offline }
    func listHome(requestID: String, package: HomePackage, price: Double) async throws { throw OnlineError.offline }
    func withdrawHome(_ id: String) async throws { throw OnlineError.offline }
    func buyPlayerHome(_ id: String, requestID: String) async throws -> HomeListingRow { throw OnlineError.offline }
    func confirmPlayerHome(_ id: String, buildingID: Int) async throws { throw OnlineError.offline }
    func friendHomes(ownerID: String) async throws -> [FriendHome] { [] }
    func likeHomeRoom(ownerID: String, key: String, room: String) async throws { throw OnlineError.offline }
    func writeHomeNote(requestID: String, ownerID: String, key: String, body: String) async throws { throw OnlineError.offline }
    func removeHomeNote(_ id: String) async throws { throw OnlineError.offline }
    func reportHomeNote(_ id: String) async throws { throw OnlineError.offline }
}

@MainActor
final class HomesAppTests: XCTestCase {
    func testAFlipShowsWornThenInWorkThenFinishedAndItsProfit() throws {
        let json = #"{"id":"a","design":"nordic.4","title":"Dark timber villa","countryCode":"NO","district":"Centre","condition":30,"price":100,"ceiling":200,"status":"sold","inspected":true,"inspectFee":5,"faults":["roof"],"level":2,"contractor":null,"extraDue":0,"spent":150,"sale":170,"secondsLeft":null,"sellFor":null,"plans":[]}"#
        var flip = try JSONDecoder().decode(HomeFlip.self, from: Data(json.utf8))
        XCTAssertEqual(flip.profit, 20)
        XCTAssertEqual(HomeFlipStage.of(flip), .finished)
        flip.status = "working"
        XCTAssertEqual(HomeFlipStage.of(flip), .working)
        flip.status = "owned"
        XCTAssertEqual(HomeFlipStage.of(flip), .worn)
    }

    private func makeStore() async -> GameStore {
        let store = GameStore()
        _ = await store.newGame(name: "Homes", countryCode: "UK")
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in Payments.playerReceives(&s, 20_000_000_000, label: "Test funds") }
        }
        return store
    }

    private func buy(_ store: GameStore, _ classID: HomeClassID) throws -> String {
        let engine = try XCTUnwrap(store.engine)
        let country = engine.homeCountry.code
        let city = try XCTUnwrap(engine.homeCities(countryCode: country).first)
        let offer = try XCTUnwrap(engine.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == classID })
        return try XCTUnwrap(store.act { (e: inout GameEngine) in e.buyHome(offerID: offer.id) }).get()
    }

    func testBuyingPutsTheHomeInYourHomes() async throws {
        let store = await makeStore()
        let cash = try XCTUnwrap(store.engine).state.cash
        let key = try buy(store, .house)
        let engine = try XCTUnwrap(store.engine)
        XCTAssertEqual(engine.homes().map(\.id), [key])
        XCTAssertLessThan(engine.state.cash, cash)
    }

    func testAParkedCarStandsOnTheDrive() async throws {
        let store = await makeStore()
        let key = try buy(store, .house)
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in
                _ = PlayerInventory.add(&s, InventoryItem(id: "test", kind: "car", title: "Car", family: "car_s", ref: "car_s", age: 3, km: 40_000, seen: 0.8, cond: 0.8, base: 200_000,
                                                          paid: 150_000, luxury: false, lock: "", repairDue: 0, repairTo: 0, repairShop: 0))
            }
        }
        store.act { (e: inout GameEngine) in _ = e.parkCar("itest", in: key, onDrive: true) }
        let parked = try XCTUnwrap(store.engine).parkedCars(in: key)
        XCTAssertEqual(parked.map(\.id), ["itest"])
        XCTAssertEqual(parked.first?.onDrive, true)
    }

    func testTheMainHomeIsNotLet() async throws {
        let store = await makeStore()
        let key = try buy(store, .flat)
        let result = try XCTUnwrap(store.act { (e: inout GameEngine) in e.letHome(key, monthlyRent: 1000) })
        guard case .failure(let why) = result else { return XCTFail("The main home was let") }
        XCTAssertEqual(why, .isMain)
        XCTAssertEqual(try XCTUnwrap(store.engine).home(key)?.letting, HomeLetting.none)
    }

    func testAnOldHomesPushOpensTheHouseScreen() async throws {
        let store = await makeStore()
        XCTAssertEqual(PushRoute.from(category: "property", message: nil, page: "homes"), .homes)
        XCTAssertEqual(PushRoute.from(category: "property", message: nil), .homes)
        store.follow(.homes)
        XCTAssertEqual(store.path(for: store.tab).last, .house(""))
    }

    func testAnOldHomesScreenOrSavedOrderDoesNotBreak() throws {
        XCTAssertEqual(try JSONDecoder().decode(NavRoute.self, from: Data("\"app.homes\"".utf8)), .house(""))
        XCTAssertEqual(try JSONDecoder().decode(NavRoute.self, from: Data("\"house.b12\"".utf8)), .house("b12"))
        XCTAssertEqual(try JSONDecoder().decode(NavRoute.self, from: JSONEncoder().encode(NavRoute.house(""))), .house(""))
        XCTAssertNil(PhoneApp(rawValue: "homes"))
        XCTAssertFalse(PhoneApp.launcher.map(\.rawValue).contains("homes"))
    }

    func testYourHomeOpensTheHouseAndSeveralOpenTheList() async throws {
        let store = await makeStore()
        XCTAssertEqual(store.houseRoute(), .house(""))
        let first = try buy(store, .house)
        XCTAssertEqual(store.houseRoute(), .house(first))
        store.openHome(buildingID: try XCTUnwrap(HomeKey.buildingID(first)))
        XCTAssertEqual(store.path(for: store.tab).last, .house(first))
        _ = try buy(store, .flat)
        XCTAssertEqual(store.houseRoute(), .house(""))
        XCTAssertEqual(store.houseRoute(first), .house(first))
    }

    func testBrowsingHomesBelongsToTheMarketplace() {
        XCTAssertEqual(PhoneTab.requested(by: .marketHomes), .buy)
        XCTAssertTrue(MarketCategory.allCases.contains(.homes))
    }

    func testThePriceStaysInsideTheAllowedRange() throws {
        let range = try XCTUnwrap(HomePriceRange(low: 85_000, high: 120_000))
        XCTAssertEqual(range.clamp(10), 85_000)
        XCTAssertEqual(range.clamp(999_999), 120_000)
        XCTAssertEqual(range.clamp(100_000), 100_000)
        XCTAssertFalse(range.allows(84_999))
        XCTAssertTrue(range.allows(120_000))
        XCTAssertNil(HomePriceRange(low: 0, high: 0))
    }

    func testShownStaysShownAndCanBeHidden() async throws {
        let store = await makeStore()
        let key = try buy(store, .flat)
        let service = HomeShareFake()
        XCTAssertFalse(try XCTUnwrap(store.engine).isHomeShown(key))
        try await HomeShowing.set(true, key: key, store: store, service: service, today: 10)
        XCTAssertTrue(try XCTUnwrap(store.engine).isHomeShown(key))
        await HomeShowing.refresh(store: store, service: service, leaving: true, today: 10)
        XCTAssertEqual(service.shared.count, 1)
        try await HomeShowing.set(false, key: key, store: store, service: service, today: 10)
        XCTAssertFalse(try XCTUnwrap(store.engine).isHomeShown(key))
        XCTAssertNil(service.shared.last?.visit)
    }

    func testAFailedRequestLeavesTheSwitchAsItWas() async throws {
        let store = await makeStore()
        let key = try buy(store, .flat)
        let service = HomeShareFake()
        service.fails = true
        do {
            try await HomeShowing.set(true, key: key, store: store, service: service, today: 10)
            XCTFail("Sharing should fail")
        } catch {}
        XCTAssertFalse(try XCTUnwrap(store.engine).isHomeShown(key))
    }

    func testAListedHomeIsShownFromOneRecordAndGoneWhenSold() async throws {
        let store = await makeStore()
        let key = try buy(store, .house)
        let package = try XCTUnwrap(store.engine?.homePackage(key))
        let service = HomeShareFake()
        service.forSale = [HomeListingRow(id: "s1", buildingID: package.buildingID, countryCode: package.countryCode, city: package.cityID, title: package.title, price: package.value,
                                          value: package.value, status: "open", seller: "Ann", mine: false, package: package)]
        let shown = await HomeSales.forSale(country: package.countryCode, service: service)
        XCTAssertEqual(shown.map(\.id), ["s1"])
        XCTAssertEqual(shown.first?.package.design, store.engine?.home(key)?.designID)
        service.forSale = []
        let after = await HomeSales.forSale(country: package.countryCode, service: service)
        XCTAssertTrue(after.isEmpty)
    }

    func testALetHomeIsPublishedWithItsDesignAndTakenBackWhenTheLettingEnds() async throws {
        let store = await makeStore()
        _ = try buy(store, .studio)
        let key = try buy(store, .house)
        let rent = try XCTUnwrap(store.engine?.home(key).flatMap { h in store.engine?.homeAverages(classID: h.classID, countryCode: h.countryCode, cityID: h.cityID)?.rent })
        _ = store.act { (e: inout GameEngine) in e.letHome(key, monthlyRent: rent) }
        let service = HomeShareFake()
        await HomeRentals.sync(store: store, service: service)
        await HomeRentals.sync(store: store, service: service)
        XCTAssertEqual(service.rentals.map(\.design), [store.engine?.home(key)?.designID])
        _ = store.act { (e: inout GameEngine) in e.stopLettingHome(key) }
        await HomeRentals.sync(store: store, service: service)
        XCTAssertTrue(service.rentals.isEmpty)
        XCTAssertEqual(service.withdrawn.count, 1)
    }
}
