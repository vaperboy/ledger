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
        let villa = try buy(&e, .manor)
        let flat = try buy(&e, .studio)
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
        let villa = try buy(&e, .manor)
        let house = try buy(&e, .terraced)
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
        let house = try buy(&e, .terraced)
        e.update { s, _, _ in
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "car"), quantity: 2, unitCost: 90_000, countryCode: s.homeCountryCode)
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

    private var artFolder: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("App/Ledger/Resources/Content/art")
    }

    private func unit(_ values: [Double]) -> Bool { values.allSatisfy { $0 >= 0 && $0 <= 1 } }

    func testEveryPictureKeyExists() {
        var keys: [String] = []
        for region in HomeArt.regions { for c in HomeCatalog.classes { keys.append("home.\(region).\(c.tier)") } }
        XCTAssertEqual(Set(keys), Set(HomeArt.data.homes.keys))
        for style in CarStyle.allCases { for angle in CarAngle.allCases { keys.append(HomeArt.carKey(style, angle: angle)) } }
        for room in HomeRoomID.allCases { for furniture in HomeCatalog.styles(.furniture) { keys.append(HomeArt.roomKey(room, furniture: furniture.id)) } }
        for wine in HomeCatalog.wines { keys.append("wine." + wine.id) }
        for key in keys {
            XCTAssertTrue(FileManager.default.fileExists(atPath: artFolder.appendingPathComponent(key + ".webp").path), key)
            if !key.hasPrefix("wine.") { XCTAssertNotNil(HomeArt.aspect(key), key) }
        }
    }

    func testEveryDesignHasItsOwnNameAndFactsThatFitThePicture() {
        XCTAssertEqual(HomeCatalog.designs.count, 24)
        XCTAssertEqual(Set(HomeCatalog.designs.map(\.title)).count, 24)
        XCTAssertEqual(Set(HomeCatalog.designs.filter(\.hasPool).map(\.id)), ["nordic.5", "europe.5", "usa.5", "usa.6", "warm.5", "warm.6"])
        for d in HomeCatalog.designs {
            XCTAssertFalse(["Studio", "Flat"].contains(d.title), d.id)
            XCTAssertTrue(d.rooms.contains(.bedroom) && !d.rooms.contains(.dock), d.id)
            XCTAssertLessThanOrEqual(d.floors, d.buildingKind == .mansion ? 3 : 2, d.id)
            XCTAssertGreaterThanOrEqual(d.plot, d.minPlot, d.id)
            XCTAssertGreaterThan(d.area, 0, d.id)
        }
        XCTAssertEqual(HomeCatalog.design(region: "nordic", .studio).title, "Fishing cottage")
    }

    func testTheServerTableHasTheSameDesignFacts() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../")
        let sql = try String(contentsOf: root.appendingPathComponent("supabase/migrations/0250_homes.sql").standardized, encoding: .utf8)
        for d in HomeCatalog.designs {
            let rooms = d.rooms.map(\.rawValue).joined(separator: ",")
            let row = "('\(d.id)', '\(d.classID.rawValue)', '\(d.title)', \(Int(d.baseCost)), \(Int(d.area)), \(d.floors), \(Int(d.plot)), \(d.garageSpaces), \(d.parking), \(d.hasPool), '{\(rooms)}')"
            XCTAssertTrue(sql.contains(row), row)
        }
    }

    func testEveryCarGetsThePictureOfItsType() {
        XCTAssertEqual(GameEngine.carStyle("car_s", kind: "car"), .hatchback)
        XCTAssertEqual(GameEngine.carStyle("car_ev", kind: "car"), .electric)
        XCTAssertEqual(GameEngine.carStyle("car_lux", kind: "car"), .saloon)
        XCTAssertEqual(GameEngine.carStyle("taxi_ev", kind: "car"), .estate)
        XCTAssertEqual(GameEngine.carStyle("pickup", kind: "van"), .pickup)
        XCTAssertEqual(GameEngine.carStyle("van_l", kind: "van"), .van)
        XCTAssertEqual(GameEngine.carStyle("car", kind: "car"), .family)
        XCTAssertEqual(GameEngine.carStyle("c13", kind: "car"), .suv)
        XCTAssertEqual(GameEngine.carStyle("c12", kind: "car"), .limousine)
        XCTAssertEqual(GameEngine.carStyle("c5", kind: "car"), .supercar)
        XCTAssertEqual(GameEngine.carStyle("c1", kind: "car"), .saloon)
        for style in CarStyle.allCases {
            for angle in [CarAngle.sw, .ne] { XCTAssertNotNil(HomeArt.data.cars[HomeArt.carKey(style, angle: angle)], "\(style) \(angle)") }
        }
    }

    func testALetHomeOffersItsDesignAndRent() throws {
        var e = try game()
        _ = try buy(&e, .studio)
        let key = try buy(&e, .house)
        let home = try XCTUnwrap(e.home(key))
        let rent = try XCTUnwrap(e.homeAverages(classID: home.classID, countryCode: home.countryCode, cityID: home.cityID)).rent
        XCTAssertTrue(e.homeRentOffers().isEmpty)
        _ = try e.letHome(key, monthlyRent: rent).get()
        XCTAssertEqual(e.homeRentOffers(), [HomeRentOffer(buildingID: home.buildingRef?.id ?? 0, design: home.designID, countryCode: home.countryCode, cityID: home.cityID, district: home.district, title: home.title, monthlyRent: rent)])
    }

    func testDriveDataStaysInsideThePicture() {
        for region in HomeArt.regions {
            for design in HomeCatalog.designs.filter({ $0.region == region }) {
                let art = HomeArt.data.homes[design.picture]
                XCTAssertEqual(art?.spots.count, design.driveSpaces, design.picture)
                for spot in art?.spots ?? [] {
                    XCTAssertTrue(spot.count == 2 && spot.allSatisfy { $0 > 0 && $0 < 1 }, design.picture)
                }
            }
        }
    }

    func testEverySpotAndFrameIsInsideThePicture() {
        for (key, plot) in HomeArt.data.homes { XCTAssertTrue(plot.spots.allSatisfy(unit), key) }
        for (key, car) in HomeArt.data.cars { XCTAssertTrue(unit(car.anchor), key) }
        XCTAssertEqual(Set(HomeArt.data.photos.keys), Set(HomeArt.data.homes.keys.map { $0 + ".photo" }))
        for (key, photo) in HomeArt.data.photos {
            XCTAssertTrue(photo.spots.allSatisfy(unit), key)
            XCTAssertEqual(photo.spots.count, HomeArt.data.homes[String(key.dropLast(6))]?.spots.count, key)
        }
        for region in HomeArt.regions {
            for c in HomeCatalog.classes {
                let design = HomeCatalog.design(region: region, c.id)
                XCTAssertEqual(HomeArt.placeOnPhoto(Array(repeating: CarStyle.saloon, count: design.driveSpaces), design: design.id).count, design.driveSpaces, design.id)
            }
        }
        for (key, frames) in HomeArt.data.frames {
            XCTAssertTrue(frames.allSatisfy { $0.count == 4 && $0.allSatisfy(unit) }, key)
        }
        for (key, shelf) in HomeArt.data.shelves { XCTAssertTrue(shelf.spots.allSatisfy(unit) && unit([shelf.bottleHeight]), key) }
        for furniture in HomeCatalog.styles(.furniture) {
            for (room, count) in [(HomeRoomID.living, 1), (.bedroom, 1), (.office, 1), (.gallery, 4)] {
                XCTAssertEqual(HomeArt.frames(HomeArt.roomKey(room, furniture: furniture.id)).count, count, room.rawValue)
            }
            XCTAssertEqual(HomeArt.shelf(HomeArt.roomKey(.cellar, furniture: furniture.id))?.spots.count, 5)
        }
    }

    func testTheDriveHoldsAsManyCarsAsItsPictureHasSpots() throws {
        for region in HomeArt.regions {
            for c in HomeCatalog.classes {
                let spots = try XCTUnwrap(HomeArt.data.homes["home.\(region).\(c.tier)"]).spots.count
                XCTAssertTrue((1...4).contains(spots), "\(region) \(c.tier)")
            }
        }
        var e = try game()
        for classID in HomeClassID.allCases {
            let key = try buy(&e, classID)
            let home = try XCTUnwrap(e.home(key))
            let picture = HomeArt.homeKey(countryCode: home.countryCode, tier: home.tier)
            XCTAssertEqual(home.driveSpaces, HomeArt.data.homes[picture]?.spots.count, classID.rawValue)
            XCTAssertEqual(HomeArt.place(Array(repeating: .saloon, count: home.driveSpaces), on: picture).count, home.driveSpaces, classID.rawValue)
        }
    }

    func testCarsStandOnTheirSpotsAtOneScale() throws {
        let key = "home.europe.5"
        let plot = try XCTUnwrap(HomeArt.data.homes[key])
        let boxes = HomeArt.place([.saloon, .hatchback, .suv], on: key, angle: .sw)
        XCTAssertEqual(boxes.count, 3)
        XCTAssertEqual(boxes.map(\.spotY), boxes.map(\.spotY).sorted())
        for box in boxes {
            let style: CarStyle = [CarStyle.saloon, .hatchback, .suv][box.index]
            let car = try XCTUnwrap(HomeArt.data.cars[HomeArt.carKey(style, angle: .sw)])
            XCTAssertEqual(box.width * plot.metresWide * car.body, style.projectedMetres, accuracy: 1e-9)
            XCTAssertEqual(box.x + car.anchor[0] * box.width, plot.spots[box.index][0], accuracy: 1e-9)
            XCTAssertEqual(box.y + car.anchor[1] * box.height, plot.spots[box.index][1], accuracy: 1e-9)
        }
    }

    func testAPictureIsMappedOntoTheFourCornersOfAFrame() throws {
        let corners = [(10.0, 20.0), (110.0, 60.0), (108.0, 190.0), (12.0, 140.0)]
        let map = try XCTUnwrap(QuadMap(width: 80, height: 60, corners: corners.map { [$0.0, $0.1] }))
        for (from, to) in zip([(0.0, 0.0), (80.0, 0.0), (80.0, 60.0), (0.0, 60.0)], corners) {
            let got = map.apply(from.0, from.1)
            XCTAssertEqual(got.x, to.0, accuracy: 1e-6)
            XCTAssertEqual(got.y, to.1, accuracy: 1e-6)
        }
    }

    func testFramesAndShelvesShowOnlyWhatIsOwned() throws {
        var e = try game()
        let key = try buy(&e, .villa)
        XCTAssertTrue(e.homeFrameArt(key, room: .gallery).isEmpty)
        XCTAssertTrue(e.homeShelfWines(key).isEmpty)
        let wine = try XCTUnwrap(HomeCatalog.wines.first)
        _ = try e.buyWine(wine.id).get()
        XCTAssertEqual(e.homeShelfWines(key), [wine.id])
    }

    func testSharingIsRememberedAndOnlySentAgainAfterAChange() throws {
        var e = try game()
        let key = try buy(&e, .house)
        XCTAssertFalse(e.isHomeShown(key))
        let share = try XCTUnwrap(e.homeShare(key))
        e.noteHomeShown(key, signature: share.signature, today: 5)
        XCTAssertTrue(e.isHomeShown(key))
        XCTAssertTrue(e.homeSharesDue(today: 9, leaving: true).isEmpty)
        addCar(&e, "new")
        XCTAssertNil(e.parkCar("inew", in: key, onDrive: true).why)
        XCTAssertTrue(e.homeSharesDue(today: 5, leaving: false).isEmpty)
        XCTAssertEqual(e.homeSharesDue(today: 6, leaving: false).map(\.key), [key])
        XCTAssertEqual(e.homeSharesDue(today: 5, leaving: true).map(\.key), [key])
        let back = try XCTUnwrap(JSONValue(encoding: e.state.homesRecord).decoded(as: HomesRecord.self))
        XCTAssertEqual(back.shown, e.state.homesRecord.shown)
        e.noteHomeHidden(key)
        XCTAssertFalse(e.isHomeShown(key))
    }

    func testASoldHomeIsNoLongerShown() throws {
        var e = try game()
        let key = try buy(&e, .flat)
        e.noteHomeShown(key, signature: "x", today: 1)
        _ = try e.sellHome(key).get()
        XCTAssertFalse(e.isHomeShown(key))
    }

    func testAHomeBuiltAfterAskingIsFoundOnce() throws {
        var e = try game()
        _ = try buy(&e, .flat)
        e.expectBuiltHome()
        _ = try buy(&e, .house)
        XCTAssertNil(e.builtHome())
        let plot = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        for _ in 0..<1500 where e.builtHome() == nil { _ = e.nextDay() }
        let key = try XCTUnwrap(e.builtHome())
        XCTAssertNotNil(e.home(key))
        e.clearBuiltHome()
        XCTAssertNil(e.builtHome())
    }

    func testThePriceRangeKeepsTheAskingPriceInside() throws {
        let range = try XCTUnwrap(HomePriceRange(low: 100.4, high: 199.6))
        XCTAssertEqual(range.low, 101)
        XCTAssertEqual(range.high, 199)
        XCTAssertEqual(range.clamp(1), 101)
        XCTAssertEqual(range.clamp(500), 199)
        XCTAssertNil(HomePriceRange(low: 0, high: 0))
    }

    func testEveryDesignHasACostAPictureAndAPhoto() {
        XCTAssertEqual(HomeCatalog.designs.count, 24)
        XCTAssertEqual(Set(HomeCatalog.designs.map(\.id)).count, 24)
        for design in HomeCatalog.designs {
            XCTAssertGreaterThan(design.baseCost, 0, design.id)
            XCTAssertNotNil(HomeArt.data.homes[design.picture], design.id)
            for key in [design.picture, design.photo] {
                XCTAssertTrue(FileManager.default.fileExists(atPath: artFolder.appendingPathComponent(key + ".webp").path), key)
            }
        }
        for region in HomeArt.regions {
            let costs = [HomeClassID.studio, .flat, .terraced, .house, .manor, .villa].map { HomeCatalog.design(region: region, $0).baseCost }
            XCTAssertEqual(costs, costs.sorted(), region)
        }
    }

    private func lease(_ id: String, tenant: Bool, building: Int, design: String, country: String, active: Bool = true, rent: Double = 900) -> HomeLeaseRow {
        HomeLeaseRow(id: id, tenant: tenant, buildingID: building, design: design, countryCode: country, city: "x", district: "Centre", title: "Pine Lane", monthlyRent: rent, termMonths: 12,
                     periodsPaid: 1, missed: 0, arrears: 0, active: active, otherName: "Sam", evictable: false)
    }

    func testARentedHomeIsUsedButNeverSoldOrLetAndGoesBack() throws {
        var e = try game()
        let design = HomeCatalog.design(countryCode: e.homeCountry.code, .manor)
        let row = lease("a", tenant: true, building: 9_000, design: design.id, country: e.homeCountry.code)
        e.applyHomeLeases([row])
        e.applyHomeLeases([row])
        let home = try XCTUnwrap(e.homes().first { $0.isRented })
        XCTAssertEqual(e.homes().count, 1)
        XCTAssertEqual(home.designID, design.id)
        XCTAssertEqual(home.value, 0)
        _ = try e.moveIntoHome(home.id).get()
        addCar(&e, "c1")
        _ = try e.parkCar("ic1", in: home.id, onDrive: true).get()
        XCTAssertEqual(e.parkedCars(in: home.id).count, 1)
        XCTAssertEqual(e.letHome(home.id, monthlyRent: 1_000).why, .rented)
        XCTAssertEqual(e.sellHome(home.id).why, .rented)
        XCTAssertNil(e.homePackage(home.id))
        XCTAssertTrue(e.homeRentOffers().isEmpty)
        XCTAssertNotNil(e.homeShare(home.id))
        e.applyHomeLeases([lease("a", tenant: true, building: 9_000, design: design.id, country: e.homeCountry.code, active: false)])
        XCTAssertTrue(e.homes().isEmpty)
        XCTAssertNil(e.state.homesRecord.homes[home.id])
        XCTAssertNil(e.state.homesRecord.main)
        XCTAssertTrue(e.parkedCars(in: home.id).isEmpty)
        XCTAssertTrue(e.cars().contains { $0.id == "ic1" && $0.homeID == nil })
        balanced(e, "rented")
    }

    func testAHomeLetToAPlayerIsHeldUntilTheLeaseEnds() throws {
        var e = try game()
        _ = try buy(&e, .studio)
        let key = try buy(&e, .house)
        let home = try XCTUnwrap(e.home(key))
        let id = try XCTUnwrap(home.buildingRef?.id)
        let rent = try XCTUnwrap(e.homeAverages(classID: home.classID, countryCode: home.countryCode, cityID: home.cityID)).rent
        _ = try e.letHome(key, monthlyRent: rent).get()
        e.applyHomeLeases([lease("b", tenant: false, building: id, design: home.designID, country: home.countryCode, rent: rent)])
        XCTAssertTrue(e.homeRentOffers().isEmpty)
        XCTAssertTrue(try XCTUnwrap(e.home(key)).isLet)
        XCTAssertNotNil(e.homeSaleQuote(key)?.refusal)
        XCTAssertEqual(e.moveIntoHome(key).why, .isLet)
        let cash = e.state.cash
        for _ in 0..<70 { _ = e.nextDay() }
        XCTAssertEqual(e.state.leases.filter { $0.building.id == id }.count, 1)
        XCTAssertNil(e.state.messages.first { $0.body.contains("Sam") && $0.title.contains("rent") })
        XCTAssertLessThanOrEqual(e.state.cash, cash)
        e.applyHomeLeases([lease("b", tenant: false, building: id, design: home.designID, country: home.countryCode, active: false, rent: rent)])
        XCTAssertFalse(try XCTUnwrap(e.home(key)).isLet)
        XCTAssertNil(e.homeSaleQuote(key)?.refusal)
        balanced(e, "let to a player")
    }

    func testRentedHomesLoadFromOldAndNewSaves() throws {
        var record = HomesRecord()
        record.tenancies = [HomeTenancy(lease: lease("c", tenant: true, building: 3, design: "nordic.4", country: "NO"), localID: 12)]
        record.landSize = 900
        XCTAssertEqual(try JSONDecoder().decode(HomesRecord.self, from: JSONEncoder().encode(record)), record)
        XCTAssertEqual(try JSONDecoder().decode(HomesRecord.self, from: Data("{}".utf8)), HomesRecord())
    }

    func testABigDesignNeedsItsOwnPlot() throws {
        var e = try game()
        let design = HomeCatalog.design(countryCode: e.homeCountry.code, .villa)
        let small = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        XCTAssertThrowsError(try e.quoteHomeBuild(plot: small, classID: .villa).get())
        e.expectBuiltHome(.villa)
        let offers = e.plotOffers(cityID: e.homeBuildCityID, kind: design.buildingKind)
        XCTAssertEqual(offers.first?.sizeM2, design.plot)
        let big = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: design.buildingKind).get()
        XCTAssertEqual(e.state.plot(big)?.sizeM2, design.plot)
        _ = try e.quoteHomeBuild(plot: big, classID: .villa).get()
        XCTAssertNil(e.state.homesRecord.landSize)
        XCTAssertTrue(e.homePlotRoom(design))
        balanced(e, "big plot")
    }

    func testFlipPaymentsAreBookedOnceAndTheGainIsTaxable() throws {
        var e = try game()
        let cash = e.state.cash
        let pay = OnlineSettlement(id: "f1", amount: -1_000, currency: e.homeCurrency.country.currencyCode, kind: "home_flip_pay", label: "Run-down home", meta: .object(["price": .number(1_000)]))
        let sale = OnlineSettlement(id: "f2", amount: 1_200, currency: e.homeCurrency.country.currencyCode, kind: "home_flip_sale", label: "Home sold",
                                    meta: .object(["price": .number(1_250), "fee": .number(50), "spent": .number(1_000)]))
        _ = e.bookOnlineSettlements([pay, sale])
        _ = e.bookOnlineSettlements([pay, sale])
        XCTAssertEqual(e.state.cash, cash + 200, accuracy: 0.01)
        XCTAssertEqual(e.state.tax.gains, 200, accuracy: 0.01)
        balanced(e, "flip")
    }

    func testHeldBidMoneyComesBackInFull() throws {
        var e = try game()
        let cash = e.state.cash
        let currency = e.homeCurrency.country.currencyCode
        let hold = OnlineSettlement(id: "h1", amount: -900, currency: currency, kind: "property_hold", label: "Money held", meta: .object(["amount": .number(900)]))
        _ = e.bookOnlineSettlements([hold])
        XCTAssertEqual(e.state.cash, cash - 900, accuracy: 0.01)
        let release = OnlineSettlement(id: "h2", amount: 900, currency: currency, kind: "property_release", label: "Held money back", meta: .object(["amount": .number(900)]))
        _ = e.bookOnlineSettlements([hold, release])
        _ = e.bookOnlineSettlements([release])
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        XCTAssertEqual(e.state.tax.gains, 0, accuracy: 0.01)
        balanced(e, "held bid")
    }

    func testWarehouseMaterialsUsedOnAFlipLeaveThePhoneToo() throws {
        var e = try game()
        let home = e.state.homeCountryCode
        let owner = e.state.playerOwner
        let timber = GoodID(rawValue: "timber")
        e.update { s, _, _ in
            s.addMarketStock(owner: owner, good: timber, quantity: 2, unitCost: 100, countryCode: home)
            s.addMarketStock(owner: owner, good: timber, quantity: 5, unitCost: 100, countryCode: "US")
        }
        let cash = e.state.cash
        let used = OnlineSettlement(id: "g1", amount: 0, currency: e.homeCurrency.country.currencyCode, kind: "home_flip_goods", label: "Materials",
                                    meta: .object(["countryCode": .string(home), "goods": .array([.object(["good": .string("timber"), "quantity": .number(4)])])]))
        _ = e.bookOnlineSettlements([used])
        _ = e.bookOnlineSettlements([used])
        XCTAssertEqual(e.state.marketStock(of: owner, good: timber, countryCode: home), 0)
        XCTAssertEqual(e.state.marketStock(of: owner, good: timber, countryCode: "US"), 3)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
    }

    func testTheSameDesignCostsTheSameEveryTime() throws {
        var e = try game()
        let size = HomeCatalog.design(countryCode: e.homeCountry.code, .terraced).plot
        let first = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house, sizeM2: size).get()
        let second = try e.buyPlot(cityID: e.homeBuildCityID, district: "Old Town", intendedKind: .house, sizeM2: size).get()
        let a = try e.quoteHomeBuild(plot: first, classID: .terraced).get()
        let b = try e.quoteHomeBuild(plot: second, classID: .terraced).get()
        XCTAssertEqual(a.cashPrice, b.cashPrice)
        XCTAssertEqual(a.cashPrice, e.homeBuildCost(.terraced, countryCode: e.homeCountry.code))
        XCTAssertThrowsError(try e.quoteHomeBuild(plot: first, classID: .villa).get())
    }

    func testABuiltHomeRemembersItsDesign() throws {
        var e = try game()
        e.expectBuiltHome(.terraced)
        let plot = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        _ = try e.signHomeBuild(plot: plot, classID: .terraced).get()
        for _ in 0..<1500 where e.builtHome() == nil { _ = e.nextDay() }
        let key = try XCTUnwrap(e.builtHome())
        let home = try XCTUnwrap(e.home(key))
        XCTAssertEqual(home.classID, .terraced)
        XCTAssertEqual(home.designID, HomeArt.region(countryCode: e.homeCountry.code) + ".3")
        XCTAssertEqual(e.homePackage(key)?.classID, .terraced)
        balanced(e, "built")
    }

    private func inDebt(_ e: inout GameEngine) {
        e.update { s, _, _ in Ledger.move(&s, -s.cash - 1_000, why: "Test debt") }
    }

    private func repossess(_ e: inout GameEngine) {
        e.update { s, _, _ in _ = ForcedSale.run(&s) }
    }

    private func repossessionNote(_ id: String, building: Int, outcome: String, net: Double, currency: String) -> OnlineSettlement {
        OnlineSettlement(id: id, amount: 0, currency: currency, kind: "repossession", label: "Public auction",
                         meta: .object(["itemKind": .string("home"), "itemID": .number(Double(building)), "outcome": .string(outcome), "net": .number(net)]))
    }

    func testTheBankPutsABuildingUpForAuctionWhenPlayersCanBid() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        repossess(&e)
        XCTAssertEqual(e.repossessionsToSend().map(\.buildingID), [id])
        XCTAssertEqual(e.homes().map(\.id), [key])
        e.noteRepossessionSent(id)
        XCTAssertTrue(e.repossessionsToSend().isEmpty)
        _ = e.bookOnlineSettlements([repossessionNote("r1", building: id, outcome: "sold", net: 500, currency: e.homeCurrencyCode)])
        XCTAssertTrue(e.state.homesRecord.repossessions.isEmpty)
        balanced(e, "auction sold")
    }

    private func securedLoan(_ e: inout GameEngine, building: Int, balance: Double) {
        e.update { s, _, _ in
            var loan = Loan(raw: [:])
            loan.id = s.makeID()
            loan.kind = "secured"
            loan.balance = balance
            loan.security = AssetRef(kind: .building, id: building)
            s.loans = [loan]
        }
    }

    private func forcedAuction(loan: Double) throws -> (GameEngine, Double) {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        securedLoan(&e, building: id, balance: loan)
        let cash = e.state.cash
        let sale = OnlineSettlement(id: "hs1", amount: 0, currency: e.homeCurrencyCode, kind: "home_sale", label: "You sold",
                                    meta: .object(["homeListingID": .string("l1"), "buildingID": .number(Double(id)), "price": .number(1_000), "fee": .number(100)]))
        let note = repossessionNote("hr1", building: id, outcome: "sold", net: 900, currency: e.homeCurrencyCode)
        _ = e.bookOnlineSettlements([sale, note])
        _ = e.bookOnlineSettlements([sale, note])
        XCTAssertTrue(e.homes().isEmpty)
        return (e, cash)
    }

    func testAForcedOnlineAuctionPaysTheMortgageFromTheMoney() throws {
        let (e, cash) = try forcedAuction(loan: 600)
        XCTAssertEqual(e.state.cash, cash + 300, accuracy: 0.01)
        XCTAssertTrue(e.state.loans.isEmpty)
        balanced(e, "forced auction with a loan")
    }

    func testAForcedOnlineAuctionThatFallsShortLeavesTheRestOwed() throws {
        let (e, cash) = try forcedAuction(loan: 1_500)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        XCTAssertEqual(e.state.loans.map(\.balance), [600])
        XCTAssertEqual(e.state.loans.compactMap(\.security), [])
        balanced(e, "forced auction short of the loan")
    }

    func testABankSaleAtOncePaysTheMortgageFromTheMoney() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        securedLoan(&e, building: id, balance: 600)
        let value = try XCTUnwrap(e.state.holdings.record(AssetRef(kind: .building, id: id))?.securityValue)
        let cash = e.state.cash
        e.sellRepossessionNow(id)
        XCTAssertEqual(e.state.cash, cash + (value * 0.75).rounded() - 600, accuracy: 1)
        XCTAssertTrue(e.state.loans.isEmpty)
        balanced(e, "bank sale with a loan")
    }

    func testAnUnsoldAuctionIsSoldByTheBankAtOnce() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        let cash = e.state.cash
        _ = e.bookOnlineSettlements([repossessionNote("r2", building: id, outcome: "unsold", net: 0, currency: e.homeCurrencyCode)])
        XCTAssertGreaterThan(e.state.cash, cash)
        XCTAssertTrue(e.homes().isEmpty)
        XCTAssertTrue(e.state.homesRecord.repossessions.isEmpty)
        balanced(e, "auction unsold")
    }

    func testAnAuctionNobodyAnsweredEndsAfterEightWeeks() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        XCTAssertEqual(e.homes().map(\.id), [key])
        e.update { s, _, _ in s.week += 8 }
        repossess(&e)
        XCTAssertTrue(e.homes().isEmpty)
        balanced(e, "auction stale")
    }

    func testABuildingAlreadyAtAuctionIsNotAlsoSoldByTheBankAfterEightWeeks() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        e.noteRepossessionSent(id)
        e.update { s, _, _ in s.week += 8 }
        let cash = e.state.cash
        repossess(&e)
        XCTAssertEqual(e.homes().map(\.id), [key])
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        let sale = OnlineSettlement(id: "hs2", amount: 0, currency: e.homeCurrencyCode, kind: "home_sale", label: "You sold",
                                    meta: .object(["homeListingID": .string("l2"), "buildingID": .number(Double(id)), "price": .number(1_000), "fee": .number(100)]))
        _ = e.bookOnlineSettlements([sale, repossessionNote("hr2", building: id, outcome: "sold", net: 900, currency: e.homeCurrencyCode)])
        XCTAssertEqual(e.state.cash, cash + 900, accuracy: 0.01)
        XCTAssertTrue(e.homes().isEmpty)
        XCTAssertTrue(e.state.homesRecord.repossessions.isEmpty)
        balanced(e, "auction answered late")
    }

    func testAnAuctionForABuildingNoLongerOwnedStopsWaiting() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        e.noteRepossessionSent(id)
        e.update { s, _, _ in s.releasePlace(AssetRef(kind: .building, id: id)) }
        repossess(&e)
        XCTAssertTrue(e.state.homesRecord.repossessions.isEmpty)
    }

    func testWithoutPlayersTheBankSellsAtOnce() throws {
        var e = try game()
        try buy(&e, .studio)
        inDebt(&e)
        repossess(&e)
        XCTAssertTrue(e.homes().isEmpty)
        XCTAssertTrue(e.repossessionsToSend().isEmpty)
    }

    func testAForcedPlaceSaleStillSettlesAfterTheSaleNote() throws {
        var e = try game()
        let key = try buy(&e, .studio)
        let id = try XCTUnwrap(HomeKey.buildingID(key))
        e.setPublicAuctions(true)
        inDebt(&e)
        repossess(&e)
        let sold = OnlineSettlement(id: "f10", amount: 500, currency: e.homeCurrencyCode, kind: "pm_sale", label: "Sold",
                                    meta: .object(["kind": .string("buildingForSale"), "assets": .array([.object(["kind": .string("building"), "id": .number(Double(id))])])]))
        _ = e.bookOnlineSettlements([sold])
        XCTAssertTrue(e.homes().isEmpty)
        XCTAssertEqual(e.state.homesRecord.repossessions.map(\.buildingID), [id])
        _ = e.bookOnlineSettlements([repossessionNote("f11", building: id, outcome: "sold", net: 500, currency: e.homeCurrencyCode)])
        XCTAssertTrue(e.state.homesRecord.repossessions.isEmpty)
        balanced(e, "forced place sale")
    }

    func testAPlotMovesFromSellerToBuyerOnce() throws {
        var seller = try game()
        var buyer = try game(seed: 9)
        let plot = try seller.buyPlot(cityID: seller.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        let package = try XCTUnwrap(seller.placePackage(plot))
        let serverID = 1_000_000_077
        let bought = OnlineSettlement(id: "p1", amount: 0, currency: buyer.homeCurrencyCode, kind: "pm_purchase", label: "Bought",
                                      meta: .object(["tradeID": .string("t1"), "kind": .string("plot"), "package": package,
                                                     "assetIDs": .array([.object(["newID": .number(Double(serverID))])])]))
        _ = buyer.bookOnlineSettlements([bought])
        _ = buyer.bookOnlineSettlements([bought])
        XCTAssertEqual(buyer.state.plotsOwned().map(\.id).count, 1)
        XCTAssertNotNil(buyer.state.holdings.record(AssetRef(kind: .plot, id: serverID)))
        let sold = OnlineSettlement(id: "p2", amount: 0, currency: seller.homeCurrencyCode, kind: "pm_sale", label: "Sold",
                                    meta: .object(["tradeID": .string("t1"), "kind": .string("plot"), "assets": .array([.object(["kind": .string("plot"), "id": .number(Double(plot.id))])])]))
        _ = seller.bookOnlineSettlements([sold])
        _ = seller.bookOnlineSettlements([sold])
        XCTAssertTrue(seller.state.plotsOwned().isEmpty)
        balanced(buyer, "plot bought")
        balanced(seller, "plot sold")
    }

    func testEveryCarIsDrawnAtItsRealSizeOnEveryDriveAndInTheGarage() throws {
        let pictures = HomeCatalog.designs.map(\.picture)
        for style in CarStyle.allCases {
            for picture in pictures {
                let plot = try XCTUnwrap(HomeArt.data.homes[picture])
                for box in HomeArt.place(Array(repeating: style, count: plot.spots.count), on: picture) {
                    let car = try XCTUnwrap(HomeArt.data.cars[HomeArt.carKey(style, angle: .sw)])
                    XCTAssertEqual(box.width * plot.metresWide * car.body, style.projectedMetres, accuracy: 1e-9, "\(style) \(picture)")
                }
            }
            let boxes = HomeArt.placeInGarage([style, style])
            XCTAssertEqual(boxes.count, 2)
            for box in boxes {
                let car = try XCTUnwrap(HomeArt.data.cars[HomeArt.carKey(style, angle: .sw)])
                XCTAssertEqual(box.width * HomeArt.data.garage.metresWide * car.body, style.projectedMetres, accuracy: 1e-9)
            }
        }
    }

    func testSellingSaysWhichCarsReallyMoveAndMovesThemToAHomeWhereTheyFit() throws {
        var e = try game()
        _ = try buy(&e, .flat)
        let villas = try offers(e).filter { $0.classID == .villa }
        let first = try e.buyHome(offerID: villas[0].id).get()
        addVehicle(&e, "limo", ref: "c12")
        try e.parkCar("ilimo", in: first, onDrive: true).get()
        XCTAssertEqual(try XCTUnwrap(e.homeSaleQuote(first)).carsThatMove, 0)
        let second = try e.buyHome(offerID: villas[1].id).get()
        XCTAssertEqual(try XCTUnwrap(e.homeSaleQuote(first)).carsThatMove, 1)
        _ = try e.sellHome(first).get()
        XCTAssertEqual(e.cars().first { $0.id == "ilimo" }?.homeID, second)
    }

    func testHomesInThreeCountriesEarnThePlaqueWhenBought() throws {
        var e = try game()
        let countries = e.data.countries.countries.map(\.code).filter { !e.homeCities(countryCode: $0).isEmpty }.prefix(3)
        for code in countries {
            let city = try XCTUnwrap(e.homeCities(countryCode: code).first)
            let o = try XCTUnwrap(e.homeOffers(countryCode: code, cityID: city.id).first)
            _ = try e.buyHome(offerID: o.id).get()
        }
        XCTAssertTrue(e.state.homesRecord.plaques.contains(HomeCollectionID.abroad.rawValue))
    }

    func testAFloorWallOrLightChoiceIsOfferedOnlyWithItsPictureForEveryFurnitureStyle() throws {
        let marble = try XCTUnwrap(HomeCatalog.style(.floor, "marble"))
        let oak = try XCTUnwrap(HomeCatalog.style(.floor, "oak"))
        let classic = try XCTUnwrap(HomeCatalog.style(.furniture, "classic"))
        XCTAssertFalse(HomeArt.offered(marble, in: .living) { _ in false })
        XCTAssertTrue(HomeArt.offered(oak, in: .living) { _ in false })
        XCTAssertTrue(HomeArt.offered(classic, in: .living) { _ in false })
        XCTAssertFalse(HomeArt.offered(marble, in: .living) { $0 == "room.living.modern.floor.marble" })
        XCTAssertTrue(HomeArt.offered(marble, in: .living) { $0.hasPrefix("room.living.") && $0.hasSuffix(".floor.marble") })
        let chosen = ["furniture": "modern", "floor": "marble", "walls": "white", "light": "soft"]
        XCTAssertEqual(HomeArt.layerKeys(.living, styles: chosen), ["room.living.modern.floor.marble", "room.living.modern.light.soft"])
    }

    func testASharedHomeSaysWhereOnTheMapItStands() throws {
        var e = try game()
        let key = try buy(&e, .house)
        XCTAssertNil(e.homeVisit(key)?.placeID)
        let ref = try XCTUnwrap(e.home(key)?.buildingRef)
        let before = try XCTUnwrap(e.homeShare(key)).signature
        e.update { s, _, _ in s.setBuildingDetail(ref, BuildingDetail.cityPlace, .string("place-1")) }
        XCTAssertEqual(e.homeVisit(key)?.placeID, "place-1")
        XCTAssertNotEqual(try XCTUnwrap(e.homeShare(key)).signature, before)
    }

    func testAGarageRefusesWhatDoesNotFit() {
        let short = HomeParking.short
        XCTAssertEqual(HomeParking.verdict(.hatchback, short), .fits)
        XCTAssertEqual(HomeParking.verdict(.limousine, short), .tooLong(car: 8.5, limit: 5.2))
        XCTAssertEqual(HomeParking.verdict(.van, short), .tooLong(car: 5.4, limit: 5.2))
        XCTAssertEqual(HomeParking.verdict(.van, HomeParking.medium), .tooHigh(car: 2.5, limit: 2.3))
        XCTAssertEqual(HomeParking.message(.limousine, .tooLong(car: 8.5, limit: 5.2)), "The limousine is 8.5 m long. This garage takes cars up to 5.2 m.")
        for style in CarStyle.allCases {
            XCTAssertEqual(HomeParking.verdict(style, HomeParking.long), .fits, style.rawValue)
            XCTAssertEqual(HomeParking.verdict(style, HomeParking.longDrive), .fits, style.rawValue)
            XCTAssertEqual(HomeParking.verdict(style, HomeParking.drive) == .fits, style != .limousine, style.rawValue)
        }
    }

    func testTheMapFindsAHomeByItsCityPlace() throws {
        var e = try game()
        let home = try garageHome(&e)
        let ref = try XCTUnwrap(home.buildingRef)
        XCTAssertNil(e.homeKey(cityPlaceID: "place-1"))
        e.update { s, _, _ in s.setBuildingDetail(ref, BuildingDetail.cityPlace, .string("place-1")) }
        XCTAssertEqual(e.homeKey(cityPlaceID: "place-1"), home.id)
        XCTAssertNil(e.homeKey(cityPlaceID: "place-2"))
    }

    func testEveryCarInTheGarageHasAShadowOnTheFloor() throws {
        for style in CarStyle.allCases {
            for box in HomeArt.placeInGarage([style, style]) {
                XCTAssertEqual(box.shadow.count, 4, style.rawValue)
                XCTAssertGreaterThan(box.shadowBlur, 0)
                XCTAssertTrue(box.shadow.allSatisfy { $0[0] > 0 && $0[0] < 1 && $0[1] > 0 && $0[1] < 1 }, style.rawValue)
            }
        }
    }

    private func garageHome(_ e: inout GameEngine) throws -> Home {
        for classID in HomeClassID.allCases {
            let o = try offer(e, classID)
            if o.garageSpaces > 0 {
                let key = try e.buyHome(offerID: o.id).get()
                return try XCTUnwrap(e.home(key))
            }
        }
        return try XCTUnwrap(nil)
    }

    private func addVehicle(_ e: inout GameEngine, _ id: String, ref: String) {
        e.update { s, _, _ in
            _ = PlayerInventory.add(&s, InventoryItem(id: id, kind: "van", title: "Van \(id)", family: ref, ref: ref, age: 1, km: 10, seen: 1, cond: 1, base: 300_000, paid: 300_000,
                                                      luxury: false, lock: "", repairDue: 0, repairTo: 0, repairShop: 0))
        }
    }

    func testAVanStaysOutOfALowGarageAndAnOldSaveIsPutRight() throws {
        var e = try game()
        let home = try garageHome(&e)
        addVehicle(&e, "v", ref: "van")
        guard HomeParking.verdict(.van, home.garageBay) != .fits else { return }
        guard case .failure(.doesNotFit) = e.parkCar("iv", in: home.id, onDrive: false) else { return XCTFail("a van fitted") }
        let advice = try XCTUnwrap(e.parkingAdvice("iv", in: home.id))
        XCTAssertTrue(advice.driveHasRoom)
        e.update { s, _, _ in
            var record = s.homesRecord
            var setup = record.homes[home.id] ?? HomeSetup()
            setup.garage = ["iv"]
            record.homes[home.id] = setup
            s.homesRecord = record
        }
        e.update { s, _, _ in }
        e.settleGarages()
        let car = try XCTUnwrap(e.cars().first { $0.id == "iv" })
        XCTAssertEqual(car.homeID, home.id)
        XCTAssertTrue(car.onDrive)
        e.settleGarages()
        XCTAssertEqual(e.cars().filter { $0.id == "iv" }.count, 1)
    }

    func testALongerGarageCostsMoneyAndTakesWeeks() throws {
        var e = try game()
        let home = try garageHome(&e)
        guard let price = e.garageExtensionCost(home.id) else { return }
        let cash = e.state.cash
        try e.extendGarage(home.id).get()
        XCTAssertEqual(cash - e.state.cash, price, accuracy: 1)
        XCTAssertNil(e.garageExtensionCost(home.id))
        XCTAssertEqual(e.home(home.id)?.garageBay.length, home.garageBay.length)
        e.update { s, _, _ in s.week += HomeParking.extensionWeeks }
        e.settleGarages()
        XCTAssertEqual(e.home(home.id)?.garageBay.length, HomeParking.long.length)
        balanced(e, "extension")
    }

    func testAGarageLookIsBoughtOnceAndKept() throws {
        var e = try game()
        let home = try garageHome(&e)
        let cash = e.state.cash
        let price = e.garageLookPrice(.classic, for: home.id)
        try e.setGarageLook(.classic, in: home.id).get()
        try e.setGarageLook(.simple, in: home.id).get()
        try e.setGarageLook(.classic, in: home.id).get()
        XCTAssertEqual(cash - e.state.cash, price, accuracy: 1)
        XCTAssertEqual(e.garageLook(home.id), .classic)
        XCTAssertEqual(e.homeVisit(home.id)?.garageLook, "classic")
        balanced(e, "garage look")
    }

    func testHomeRegionsFollowTheCountry() {
        XCTAssertEqual(["NO", "FI", "US", "CA", "ES", "AU", "SG", "FR", "UK", "JP"].map { HomeArt.region(countryCode: $0) },
                       ["nordic", "nordic", "usa", "usa", "warm", "warm", "warm", "europe", "europe", "europe"])
    }
}

private extension Result {
    var why: Failure? { if case .failure(let why) = self { return why }; return nil }
}
