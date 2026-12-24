import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Property
@testable import Simulation

final class HomesTests: XCTestCase {
    private func game(cash: Double = 20_000_000_000, seed: Int = 7) throws -> GameEngine { try BuildTestSupport.engine(seed: seed, cash: cash) }

    private func balanced(_ e: GameEngine, _ what: String) { XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(what): \(Ledger.gaps(e.state))") }

    private func offers(_ e: GameEngine) throws -> [HomeOffer] {
        let country = e.homeCountry.code
        let city = try XCTUnwrap(e.homeCities(countryCode: country).first)
        return e.homeOffers(countryCode: country, cityID: city.id)
    }

    private func offer(_ e: GameEngine, _ classID: HomeClassID) throws -> HomeOffer { try XCTUnwrap(try offers(e).first { $0.classID == classID }) }

    @discardableResult
    private func buy(_ e: inout GameEngine, _ classID: HomeClassID) throws -> String {
        let o = try offer(e, classID)
        return try e.buyHome(offerID: o.id).get()
    }

    private func addCar(_ e: inout GameEngine, _ id: String) {
        e.update { s, _, _ in
            _ = PlayerInventory.add(&s, InventoryItem(id: id, kind: "car", title: "Car \(id)", family: "car_s", ref: "car_s", age: 3, km: 40_000, seen: 0.8, cond: 0.8, base: 200_000, paid: 150_000, luxury: false,
                                                      lock: "", repairDue: 0, repairTo: 0, repairShop: 0))
        }
    }

    func testEveryClassIsOfferedAndPricesRiseWithSize() throws {
        let e = try game()
        let all = try offers(e)
        var last = 0.0
        for classID in HomeClassID.allCases {
            let here = all.filter { $0.classID == classID }
            XCTAssertEqual(here.count, 2, classID.rawValue)
            let average = try XCTUnwrap(here.first).averagePrice
            XCTAssertGreaterThan(average, last, classID.rawValue)
            last = average
            for o in here { XCTAssertEqual(o.price / average, 1, accuracy: 0.6) }
        }
        XCTAssertEqual(all, try offers(e))
    }

    func testHomesCanBeBoughtInAnotherCountry() throws {
        var e = try game()
        let other = try XCTUnwrap(e.data.countries.countries.first { $0.code != e.homeCountry.code && !e.homeCities(countryCode: $0.code).isEmpty })
        let city = try XCTUnwrap(e.homeCities(countryCode: other.code).first)
        let o = try XCTUnwrap(e.homeOffers(countryCode: other.code, cityID: city.id).first)
        let key = try e.buyHome(offerID: o.id).get()
        XCTAssertEqual(e.home(key)?.countryCode, other.code)
        balanced(e, "abroad")
    }

    func testBuyingTakesTheCashOnceAndTheHomeIsOwned() throws {
        var e = try game()
        let o = try offer(e, .house)
        let cash = e.state.cash
        let key = try e.buyHome(offerID: o.id).get()
        XCTAssertEqual(e.state.cash, cash - o.price, accuracy: 1)
        let home = try XCTUnwrap(e.home(key))
        XCTAssertTrue(home.isMain)
        XCTAssertEqual(home.paid, o.price, accuracy: 1)
        XCTAssertEqual(home.value, o.price, accuracy: o.price * 0.05)
        XCTAssertEqual(e.home(buildingID: try XCTUnwrap(HomeKey.buildingID(key)))?.id, key)
        XCTAssertEqual(e.buyHome(offerID: o.id), .failure(.gone))
        balanced(e, "buy")
    }

    func testBuyingWithoutCashChangesNothing() throws {
        var e = try game(cash: 0)
        let o = try offer(e, .villa)
        let before = e.state.cash
        XCTAssertEqual(e.buyHome(offerID: o.id), .failure(.notEnoughCash))
        XCTAssertEqual(e.state.cash, before)
        XCTAssertTrue(e.homes().isEmpty)
    }

    func testBuyingAndSellingAtOnceLosesTheFee() throws {
        var e = try game()
        let cash = e.state.cash
        let key = try buy(&e, .flat)
        let quote = try XCTUnwrap(e.homeSaleQuote(key))
        let got = try e.sellHome(key).get()
        XCTAssertEqual(got, quote.price - quote.fee, accuracy: 1)
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertTrue(e.homes().isEmpty)
        XCTAssertNil(e.state.homesRecord.main)
        XCTAssertEqual(e.sellHome(key), .failure(.notOwned))
        balanced(e, "sell")
    }

    func testContractPurchaseOwesTheRestAndBlocksSale() throws {
        var e = try game()
        let o = try offer(e, .house)
        let quote = try XCTUnwrap(e.quoteHomeContract(offerID: o.id))
        let cash = e.state.cash
        let key = try e.signHomeContract(offerID: o.id).get()
        XCTAssertLessThan(cash - e.state.cash, o.price)
        XCTAssertGreaterThan(cash - e.state.cash, 0)
        XCTAssertEqual(quote.cashPrice, o.price, accuracy: 1)
        XCTAssertGreaterThan(quote.deposit, 0)
        XCTAssertEqual(e.sellHome(key), .failure(.underContract))
        balanced(e, "contract")
    }

    func testOnlyOneMainHomeAndTheMainHomeCannotBeLet() throws {
        var e = try game()
        let first = try buy(&e, .studio)
        let second = try buy(&e, .flat)
        XCTAssertEqual(e.homes().filter(\.isMain).map(\.id), [first])
        XCTAssertEqual(e.letHome(first, monthlyRent: 1000).why, .isMain)
        XCTAssertNil(e.moveIntoHome(second).why)
        XCTAssertEqual(e.homes().filter(\.isMain).map(\.id), [second])
        XCTAssertNil(e.moveOutOfHome().why)
        XCTAssertTrue(e.homes().filter(\.isMain).isEmpty)
    }

    func testLettingListsOnAirStayAndCanBeEnded() throws {
        var e = try game()
        _ = try buy(&e, .studio)
        let key = try buy(&e, .flat)
        let home = try XCTUnwrap(e.home(key))
        let rent = try XCTUnwrap(e.homeAverages(classID: home.classID, countryCode: home.countryCode, cityID: home.cityID)).rent
        XCTAssertNil(e.letHome(key, monthlyRent: rent).why)
        XCTAssertTrue(try XCTUnwrap(e.home(key)).isLet)
        XCTAssertEqual(e.sellHome(key), .failure(.isLet))
        XCTAssertNil(e.stopLettingHome(key).why)
        XCTAssertFalse(try XCTUnwrap(e.home(key)).isLet)
        balanced(e, "letting")
    }

    func testACarStandsInOnePlaceAndSpacesAreCounted() throws {
        var e = try game()
        let villa = try buy(&e, .villa)
        let flat = try buy(&e, .flat)
        addCar(&e, "a")
        addCar(&e, "b")
        XCTAssertNil(e.parkCar("ia", in: flat, onDrive: true).why)
        XCTAssertEqual(e.parkCar("ib", in: flat, onDrive: true).why, .noSpace)
        XCTAssertNil(e.parkCar("ia", in: villa, onDrive: false).why)
        XCTAssertEqual(e.parkedCars(in: flat).count, 0)
        XCTAssertEqual(e.parkedCars(in: villa).map(\.id), ["ia"])
        XCTAssertNil(e.parkCar("ib", in: flat, onDrive: true).why)
        XCTAssertEqual(e.cars().filter { $0.homeID != nil }.count, 2)
        XCTAssertNil(e.unparkCar("ib").why)
        XCTAssertEqual(e.parkedCars(in: flat).count, 0)
    }

    func testSellingACarFreesItsSpaceAndSellingAHomeMovesCars() throws {
        var e = try game()
        let villa = try buy(&e, .villa)
        let house = try buy(&e, .house)
        addCar(&e, "a")
        addCar(&e, "b")
        XCTAssertNil(e.parkCar("ia", in: house, onDrive: true).why)
        XCTAssertNil(e.parkCar("ib", in: house, onDrive: false).why)
        e.update { s, _, _ in PlayerInventory.remove(&s, id: "a") }
        XCTAssertEqual(e.parkedCars(in: house).map(\.id), ["ib"])
        let quote = try XCTUnwrap(e.homeSaleQuote(house))
        XCTAssertEqual(quote.cars, 1)
        XCTAssertEqual(quote.carsThatMove, 1)
        _ = try e.sellHome(house).get()
        XCTAssertEqual(e.parkedCars(in: villa).map(\.id), ["ib"])
        XCTAssertEqual(e.cars().count, 1)
        balanced(e, "sell with cars")
    }

    func testACarFromYourFactoryLeavesStockAndCanBeParked() throws {
        var e = try game()
        let house = try buy(&e, .house)
        e.update { s, _, _ in
            let id = s.makeID()
            try? s.holdings.add(HoldingRecord(ref: AssetRef(kind: .stockLot, id: id), owner: s.playerOwner,
                                              detail: [StockDetail.good: "car", StockDetail.quantity: 2, StockDetail.unitCost: 90_000, StockDetail.week: 0, StockDetail.warehouse: 0, StockDetail.value: 180_000]))
        }
        XCTAssertEqual(e.ownProducedVehicles().map(\.quantity), [2])
        let car = try e.takeOwnProducedVehicle("car").get()
        XCTAssertEqual(e.ownProducedVehicles().map(\.quantity), [1])
        XCTAssertTrue(e.cars().contains { $0.id == car })
        XCTAssertNil(e.parkCar(car, in: house, onDrive: false).why)
        XCTAssertEqual(e.takeOwnProducedVehicle("van"), .failure(.noStock))
    }

    func testRoomStylesCostOnceAndOutdoorRoomsHaveNoFloor() throws {
        var e = try game()
        let house = try buy(&e, .house)
        let style = try XCTUnwrap(HomeCatalog.styles(.floor).first { $0.basePrice > 0 })
        let cash = e.state.cash
        XCTAssertNil(e.chooseHomeStyle(house, room: .living, slot: .floor, style: style.id).why)
        let paid = cash - e.state.cash
        XCTAssertGreaterThan(paid, 0)
        XCTAssertNil(e.chooseHomeStyle(house, room: .living, slot: .floor, style: HomeCatalog.styles(.floor)[0].id).why)
        XCTAssertNil(e.chooseHomeStyle(house, room: .living, slot: .floor, style: style.id).why)
        XCTAssertEqual(cash - e.state.cash, paid, accuracy: 1)
        XCTAssertEqual(e.homeRoom(house, .living)?.chosen[.floor], style.id)
        XCTAssertEqual(e.chooseHomeStyle(house, room: .garden, slot: .floor, style: style.id).why, .notPossible)
        XCTAssertEqual(e.chooseHomeStyle(house, room: .dock, slot: .light, style: "x").why, .noRoom)
        balanced(e, "styles")
    }

    func testWineIsBoughtPlacedAgesAndSells() throws {
        var e = try game()
        let villa = try buy(&e, .villa)
        let wine = HomeCatalog.wines[1]
        let cash = e.state.cash
        let bottle = try e.buyWine(wine.id).get()
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertNil(e.placeHomeThing(bottle, home: villa, room: .cellar).why)
        XCTAssertEqual(e.homeRoom(villa, .cellar)?.things.map(\.id), [bottle])
        let bought = try XCTUnwrap(e.homeThings().first { $0.id == bottle }).value
        e.update { s, _, _ in s.week += 104 }
        e.runHomesWeek()
        let older = try XCTUnwrap(e.homeThings().first { $0.id == bottle }).value
        XCTAssertEqual(older, bought * wine.ageFactor(years: 2), accuracy: 2)
        XCTAssertGreaterThan(older, bought)
        let got = try e.sellWine(bottle).get()
        XCTAssertEqual(got, older * (1 - Luxury.sellFee), accuracy: 2)
        XCTAssertTrue(e.homeRoom(villa, .cellar)?.things.isEmpty ?? false)
        XCTAssertEqual(e.sellWine(bottle), .failure(.notOwned))
        balanced(e, "wine")
    }

    func testWineFallsAfterItsPeak() {
        let wine = HomeCatalog.wines[0]
        XCTAssertGreaterThan(wine.ageFactor(years: wine.peakYears), wine.ageFactor(years: wine.peakYears + 3))
        XCTAssertGreaterThanOrEqual(wine.ageFactor(years: wine.peakYears + 100), wine.ageFactor(years: wine.peakYears) * 0.5 - 0.001)
    }

    func testAThingIsInOneRoomAndAFullCellarGivesAPlaqueAndNoMoney() throws {
        var e = try game()
        let villa = try buy(&e, .villa)
        var bottles: [String] = []
        for wine in HomeCatalog.wines { bottles.append(try e.buyWine(wine.id).get()) }
        XCTAssertNil(e.placeHomeThing(bottles[0], home: villa, room: .kitchen).why)
        XCTAssertNil(e.placeHomeThing(bottles[0], home: villa, room: .cellar).why)
        XCTAssertEqual(e.homeThings().filter { $0.id == bottles[0] }.map(\.room), [.cellar])
        let cash = e.state.cash
        for bottle in bottles.dropFirst() { XCTAssertNil(e.placeHomeThing(bottle, home: villa, room: .cellar).why) }
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.homeCollections().first { $0.id == .cellar }?.earned, true)
        XCTAssertNil(e.removeHomeThing(bottles[0]).why)
        XCTAssertEqual(e.homeCollections().first { $0.id == .cellar }?.earned, true)
    }

    func testAWeekCostsTaxAndPower() throws {
        var e = try game()
        let house = try buy(&e, .house)
        let cost = e.homeWeeklyCost(house)
        XCTAssertGreaterThan(cost, 0)
        let cash = e.state.cash
        e.runHomesWeek()
        XCTAssertEqual(cash - e.state.cash, cost, accuracy: 1)
        balanced(e, "week")
    }

    func testAnOldSaveLoadsWithNoHomesAndTheRecordSurvivesASave() throws {
        var e = try game()
        XCTAssertEqual(e.state.homesRecord, HomesRecord())
        XCTAssertNil(e.state.rest["homes"])
        let house = try buy(&e, .house)
        addCar(&e, "a")
        XCTAssertNil(e.parkCar("ia", in: house, onDrive: true).why)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(back.homesRecord, e.state.homesRecord)
        let partial = try JSONDecoder().decode(HomesRecord.self, from: Data("{}".utf8))
        XCTAssertEqual(partial, HomesRecord())
    }

    func testAHomeSoldToAPlayerMovesHomeAndMoneyOnce() throws {
        var seller = try game(seed: 3)
        let key = try buy(&seller, .house)
        let package = try XCTUnwrap(seller.homePackage(key))
        let buildingID = try XCTUnwrap(HomeKey.buildingID(key))
        var buyer = try game(seed: 9)
        let cash = buyer.state.cash
        let made = try XCTUnwrap(buyer.receiveBoughtHome(package, saleID: "s1", price: package.value))
        XCTAssertEqual(buyer.receiveBoughtHome(package, saleID: "s1", price: package.value), made)
        XCTAssertEqual(buyer.homes().map(\.id), [made])
        XCTAssertEqual(buyer.state.cash, cash)
        XCTAssertEqual(try XCTUnwrap(buyer.home(made)).value, package.value, accuracy: package.value * 0.05)
        let paid = OnlineSettlement(id: "b1", amount: 0, currency: buyer.homeCurrencyCode, kind: "home_buy", label: "You bought a home",
                                    meta: .object(["homeListingID": "s1", "price": .number(package.value)]))
        _ = buyer.bookOnlineSettlements([paid])
        _ = buyer.bookOnlineSettlements([paid])
        XCTAssertEqual(cash - buyer.state.cash, package.value, accuracy: 1)
        let sellerCash = seller.state.cash
        let fee = (package.value * 0.04).rounded()
        let sold = OnlineSettlement(id: "a1", amount: 0, currency: seller.homeCurrencyCode, kind: "home_sale", label: "You sold a home",
                                    meta: .object(["homeListingID": "s1", "price": .number(package.value), "fee": .number(fee), "buildingID": .number(Double(buildingID))]))
        _ = seller.bookOnlineSettlements([sold])
        _ = seller.bookOnlineSettlements([sold])
        XCTAssertTrue(seller.homes().isEmpty)
        XCTAssertEqual(seller.state.cash - sellerCash, package.value - fee, accuracy: 1)
        balanced(buyer, "player buy")
        balanced(seller, "player sale")
    }

    func testDriveDataStaysInsideThePicture() {
        for tier in 1...5 {
            let spots = HomeArt.spots(tier: tier)
            XCTAssertGreaterThanOrEqual(spots.count, HomeCatalog.classes.first { $0.tier == tier }?.driveSpaces ?? 0)
            for s in spots {
                XCTAssertTrue(s.x - s.width / 2 >= -0.05 && s.x + s.width / 2 <= 1.05 && s.y > 0.5 && s.y <= 1)
                XCTAssertGreaterThan(s.shadowOpacity, 0)
            }
        }
    }
}

private extension Result {
    var why: Failure? { if case .failure(let why) = self { return why }; return nil }
}
