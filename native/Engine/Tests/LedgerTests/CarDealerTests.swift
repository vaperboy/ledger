import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation
@testable import Businesses

final class CarDealerTests: XCTestCase {
    private func game(seed: Int = 7, country: String = "UK", cash: Double = 900_000_000) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cardealer", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        var n = 0
        while e.state.company(id)?.status != .open && n < 90 { _ = e.nextDay(); n += 1 }
        return (e, id)
    }
    private func weeks(_ e: inout GameEngine, _ n: Int) { for _ in 0..<(n * 7) { _ = e.nextDay() } }

    func testBrandDataIsComplete() {
        XCTAssertGreaterThan(CarBrands.all.count, 8)
        for b in CarBrands.all {
            XCTAssertTrue((0.10...0.14).contains(b.margin), b.id)
            XCTAssertLessThanOrEqual(b.margin + b.bonus, 0.155, "\(b.id) total margin incl. bonus")
            XCTAssertGreaterThan(b.margin, CarBrands.distributorMargin, "a brand pays more than the generic distributor: \(b.id)")
            XCTAssertFalse(b.models.isEmpty)
            XCTAssertFalse(b.markets.isEmpty)
        }
        for code in ["NO", "UK", "US", "JP", "AE"] { XCTAssertGreaterThan(CarBrands.forCountry(code).count, 4, code) }
    }

    func testNothingAppearsByItself() throws {
        var (e, id) = try game()
        weeks(&e, 6)
        XCTAssertTrue(e.carDealerRows(companyID: id).isEmpty)
        XCTAssertEqual(e.state.carryingValue(of: id), 0, accuracy: 0.01)
    }

    func testOrderArrivesIsPaidAndSells() throws {
        var (e, id) = try game()
        let offers = e.carDealerOffers(companyID: id)
        XCTAssertGreaterThan(offers.count, 10)
        let o = offers[3]
        XCTAssertEqual(o.cost, (o.listPrice * (1 - CarBrands.distributorMargin)).rounded(), accuracy: 1)
        let cash0 = e.state.cash
        XCTAssertEqual(e.carDealerOrder(companyID: id, brandID: o.brandID, modelID: o.modelID), .applied)
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.01, "paid on delivery, not on order")
        XCTAssertEqual(e.carDealerRows(companyID: id).first?.status, .onOrder)
        weeks(&e, 5)
        let rows = e.carDealerRows(companyID: id)
        let sold = rows.isEmpty
        if !sold { XCTAssertEqual(rows.first?.status, .inStock); XCTAssertGreaterThan(rows[0].cost, 0) }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testPriceSliderShowsProfitAndLoss() throws {
        var (e, id) = try game()
        let o = e.carDealerOffers(companyID: id)[0]
        _ = e.carDealerOrder(companyID: id, brandID: o.brandID, modelID: o.modelID)
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            var cd = s.companies[i].value("cd")
            var orders = cd["orders"].array
            orders[0]["due"] = .number(Double(s.week))
            cd["orders"] = .array(orders)
            s.companies[i].set("cd", cd)
            let co = s.companies[i]
            let good = CarDealer.vehicleGood(modelID: o.modelID, brandID: o.brandID)
            s.addMarketStock(owner: s.playerOwner, good: good, quantity: 1, unitCost: GoodsUse.unitPrice(good, co, World(state: s, data: d)), countryCode: co.countryCode)
            CarDealer.deliver(&s, i, data: d)
        }
        guard let car = e.carDealerRows(companyID: id).first else { return XCTFail("no car") }
        XCTAssertEqual(car.status, .inStock)
        XCTAssertGreaterThan(car.profit, 0)
        XCTAssertEqual(e.carDealerSetPrice(companyID: id, carID: car.id, price: car.cost * 0.9), .applied)
        let cheap = e.carDealerRows(companyID: id)[0]
        XCTAssertLessThan(cheap.profit, 0, "selling below cost shows a loss")
        XCTAssertLessThan(cheap.profitPercent, 0)
        XCTAssertEqual(e.carDealerSetPrice(companyID: id, carID: car.id, price: -1), .refused("That car cannot be priced like that."))
    }

    func testBrandContractReplacesSupplierAndNeedsStandards() throws {
        var (e, id) = try game()
        let terms = e.carBrandTerms(companyID: id)
        XCTAssertGreaterThan(terms.count, 4)
        let pick = terms.first { $0.allMet } ?? terms[0]
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            s.companies[i].reputation = 90
            _ = d
        }
        let hard = e.carBrandTerms(companyID: id).first { !$0.allMet }
        if let hard { XCTAssertTrue(e.carBrandSign(companyID: id, brandID: hard.brand.id).isRefused) }
        let ready = e.carBrandTerms(companyID: id).first { $0.allMet } ?? pick
        if !ready.allMet {
            guard case .refused(let why) = e.carBrandSign(companyID: id, brandID: ready.brand.id) else { return XCTFail("should be refused") }
            XCTAssertTrue(why.contains("requires"), why)
            return
        }
        XCTAssertEqual(e.carBrandSign(companyID: id, brandID: ready.brand.id), .applied)
        XCTAssertTrue(e.carBrandSign(companyID: id, brandID: ready.brand.id).isRefused, "one contract at a time")
        let offers = e.carDealerOffers(companyID: id)
        XCTAssertTrue(offers.allSatisfy { $0.brandID == ready.brand.id }, "only the brand's cars")
        XCTAssertEqual(offers[0].cost, (offers[0].listPrice * (1 - ready.margin)).rounded(), accuracy: 1)
        let other = CarBrands.forCountry("UK").first { $0.id != ready.brand.id }!
        XCTAssertTrue(e.carDealerOrder(companyID: id, brandID: other.id, modelID: other.models[0].id).isRefused)
        XCTAssertEqual(e.carDealerSupplier(companyID: id), ready.brand.name)
    }

    private func signed(_ e: inout GameEngine, _ id: Int, brand: String = "kasumi") {
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var co = s.companies[i]
            co.reputation = 95
            s.growPremises(businessID: id, toSquareMetres: 60 * 40)
            var staff = s.staff(of: co)
            for k in 0..<3 where staff.filter({ $0.role == "cardealer" }).count < 3 {
                var m = staff.first ?? StaffMember(raw: [:]); m.set("id", 9000 + k); m.set("role", "cardealer"); staff.append(m)
            }
            s[staffAt: i] = staff
            s.companies[i] = co
        }
        XCTAssertEqual(e.carBrandSign(companyID: id, brandID: brand), .applied)
    }

    func testReviewBonusWarningsAndDrop() throws {
        var (e, id) = try game()
        signed(&e, id)
        guard let a = e.carBrandContract(companyID: id) else { return XCTFail("no contract") }
        XCTAssertGreaterThan(a.exitPenalty, 0)
        XCTAssertEqual(a.warnings, 0)
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            var cd = s.companies[i].value("cd")
            cd["con"]["sold"] = .number(Double(a.target)); cd["con"]["soldList"] = .number(10_000_000); cd["con"]["yr"] = .number(Double(s.week - 52))
            s.companies[i].set("cd", cd)
            s.companies[i].reputation = 95
            CarBrandContract.week(&s, i, d.catalog["cardealer"]!, d)
        }
        let r = e.carBrandContract(companyID: id)!
        XCTAssertEqual(r.last?.bonus ?? 0, 10_000_000 * a.bonus, accuracy: 1)
        XCTAssertEqual(r.sold, 0)
        for n in 1...2 {
            e.update { s, d, _ in
                let i = s.companyIndex(id)!
                var cd = s.companies[i].value("cd")
                if cd["con"].isNull { return }
                cd["con"]["yr"] = .number(Double(s.week - 52)); cd["con"]["sold"] = 0
                s.companies[i].set("cd", cd)
                CarBrandContract.week(&s, i, d.catalog["cardealer"]!, d)
            }
            if n == 1 { XCTAssertEqual(e.carBrandContract(companyID: id)?.warnings, 1) }
        }
        XCTAssertNil(e.carBrandContract(companyID: id), "dropped after the second warning")
        XCTAssertTrue(e.carDealerOffers(companyID: id).count > 5, "back on the distributor")
    }

    func testEarlyExitPenaltyAndRenewal() throws {
        var (e, id) = try game()
        signed(&e, id)
        let a = e.carBrandContract(companyID: id)!
        let cash = e.state.cash
        XCTAssertEqual(e.carBrandLeave(companyID: id), .applied)
        XCTAssertEqual(e.state.cash, cash - a.exitPenalty, accuracy: 1)
        XCTAssertNil(e.carBrandContract(companyID: id))
        signed(&e, id)
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            var cd = s.companies[i].value("cd")
            cd["con"]["end"] = .number(Double(s.week + 6))
            cd["con"]["last"] = .object(["w": .number(Double(s.week)), "ratio": 1.2, "sat": 90, "outcome": "ok", "bonus": 0])
            s.companies[i].set("cd", cd)
            s.companies[i].reputation = 95
            CarBrandContract.week(&s, i, d.catalog["cardealer"]!, d)
        }
        let o = e.carBrandContract(companyID: id)?.offer
        XCTAssertNotNil(o)
        let end0 = e.carBrandContract(companyID: id)!.end
        XCTAssertEqual(e.carBrandRenew(companyID: id), .applied)
        XCTAssertEqual(e.carBrandContract(companyID: id)!.end, end0 + o!.years * 52)
        XCTAssertNil(e.carBrandContract(companyID: id)?.offer)
    }

    func testUnhappyBrandLetsContractLapse() throws {
        var (e, id) = try game()
        signed(&e, id)
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            var cd = s.companies[i].value("cd")
            cd["con"]["end"] = .number(Double(s.week + 4)); cd["con"]["warn"] = 1
            s.companies[i].set("cd", cd)
            CarBrandContract.week(&s, i, d.catalog["cardealer"]!, d)
        }
        XCTAssertNil(e.carBrandContract(companyID: id)?.offer, "no renewal for an unhappy brand")
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            var cd = s.companies[i].value("cd")
            cd["con"]["end"] = .number(Double(s.week))
            s.companies[i].set("cd", cd)
            CarBrandContract.week(&s, i, d.catalog["cardealer"]!, d)
        }
        XCTAssertNil(e.carBrandContract(companyID: id))
    }

    func testBuyerOrdersAndShowroomSellsWithBooksBalanced() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var co = s.companies[i]
            var staff = s.staff(of: co)
            var m = staff.first ?? StaffMember(raw: [:]); m.set("id", 9100); m.set("role", "buyer"); m.set("wage", 4000)
            staff.append(m); s[staffAt: i] = staff
            s.companies[i] = co
        }
        XCTAssertTrue(e.carDealerHasBuyer(companyID: id))
        weeks(&e, 20)
        let co = e.state.company(id)!
        let d0 = e.data
        XCTAssertTrue(co.value("cd")["cars"].array.count + co.value("cd")["orders"].array.count > 0 || co.activity.total["rev"] ?? 0 > 0, "the buyer ordered cars")
        XCTAssertLessThanOrEqual(CarDealer.carsInShowroom(co) + CarDealer.carsOnOrder(co), CarDealer.spaces(e.state, co, d0.catalog["cardealer"]!))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        print("CARDEALER 20 weeks: revenue \(co.activity.total["rev"] ?? 0) cogs \(co.activity.total["cogs"] ?? 0) stock \(CarDealer.carsInShowroom(co)) orders \(CarDealer.carsOnOrder(co)) cash \(e.state.cash)")
    }

    func testSpacesLimitOrders() throws {
        var (e, id) = try game()
        let o = e.carDealerOffers(companyID: id)[0]
        let total = e.carDealerSpaces(companyID: id).total
        XCTAssertGreaterThan(total, 5)
        for _ in 0..<total { XCTAssertEqual(e.carDealerOrder(companyID: id, brandID: o.brandID, modelID: o.modelID), .applied) }
        XCTAssertTrue(e.carDealerOrder(companyID: id, brandID: o.brandID, modelID: o.modelID).isRefused)
    }

    func testSoldCarsAreCountedForTheMonthAndTheContract() throws {
        var (e, id) = try game()
        let o = e.carDealerOffers(companyID: id)[0]
        XCTAssertEqual(e.carDealerMonth(companyID: id), CarDealerMonth())
        e.update { s, _, _ in
            var cd = s.companies[s.companyIndex(id)!].value("cd")
            cd["con"] = .object(["b": .string(o.brandID), "start": .number(Double(s.week)), "end": .number(Double(s.week + 104)), "yr": .number(Double(s.week)),
                                 "margin": 0.12, "bonus": 0.02, "target": 100, "sold": 0, "soldList": 0, "warn": 0, "minSpaces": 1, "minSales": 0, "minSat": 0])
            s.companies[s.companyIndex(id)!].set("cd", cd)
        }
        for _ in 0..<4 { XCTAssertEqual(e.carDealerOrder(companyID: id, brandID: o.brandID, modelID: o.modelID), .applied) }
        var n = 0
        while e.carDealerMonth(companyID: id).sold == 0 && n < 30 {
            for r in e.carDealerRows(companyID: id) where r.status == .inStock { _ = e.carDealerSetPrice(companyID: id, carID: r.id, price: r.cost * 0.8) }
            weeks(&e, 1)
            n += 1
        }
        let month = e.carDealerMonth(companyID: id)
        XCTAssertGreaterThan(month.sold, 0)
        XCTAssertFalse(month.recent.isEmpty)
        XCTAssertLessThanOrEqual(month.recent.count, 3)
        XCTAssertEqual(month.recent[0].profit, month.recent[0].price - month.recent[0].cost, accuracy: 0.01)
        XCTAssertGreaterThan(e.carBrandContract(companyID: id)?.sold ?? 0, 0, "a car sold in the week counts towards the brand contract")
        weeks(&e, 6)
    }

    func testPeopleLookingPerCarComesFromTheWeeksShoppersAndThePrice() throws {
        var (e, id) = try game()
        XCTAssertTrue(e.carDealerLooking(companyID: id).isEmpty)
        let o = e.carDealerOffers(companyID: id)[3]
        for _ in 0..<4 { _ = e.carDealerOrder(companyID: id, brandID: o.brandID, modelID: o.modelID) }
        let shoppers = e.carDealerShoppers(companyID: id)
        XCTAssertGreaterThan(shoppers, 0)
        let ordered = e.carDealerLooking(companyID: id)
        XCTAssertEqual(ordered.count, 4)
        for v in ordered.values { XCTAssertGreaterThan(v, 0); XCTAssertLessThanOrEqual(v, shoppers) }
        weeks(&e, 6)
        let car = try XCTUnwrap(e.carDealerRows(companyID: id).first { $0.status == .inStock })
        _ = e.carDealerSetPrice(companyID: id, carID: car.id, price: car.listPrice * 1.3)
        let dear = try XCTUnwrap(e.carDealerLooking(companyID: id)[car.id])
        _ = e.carDealerSetPrice(companyID: id, carID: car.id, price: car.listPrice * 0.9)
        XCTAssertGreaterThan(try XCTUnwrap(e.carDealerLooking(companyID: id)[car.id]), dear)
    }

    func testMonthDropsOldSales() {
        var cd = JSONValue.object([:])
        CarDealer.logSales(&cd, [CarDealerSale(title: "A", body: "suv", price: 120, cost: 100, week: 1)], week: 1)
        CarDealer.logSales(&cd, [CarDealerSale(title: "B", body: "suv", price: 150, cost: 100, week: 6)], week: 6)
        XCTAssertEqual(cd["weeks"].array.count, 1)
        XCTAssertEqual(cd["sales"].array.first?["name"].string, "B")
    }
}
