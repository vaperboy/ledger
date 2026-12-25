import XCTest
import GameCore
import Countries
import Finance
import PlayerMarket
import OnlineLogic
@testable import Businesses
@testable import Events
@testable import Simulation
@testable import SaveSystem

final class PlayerBusinessSalesOnlineTests: XCTestCase {
    private func shop(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000) }
        }
        return (e, id)
    }

    private func listWhole(_ e: inout GameEngine, _ id: Int) throws -> Int {
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        return try XCTUnwrap(e.listBusinessForSale(companyID: id, price: reference).listingID)
    }

    private func listShare(_ e: inout GameEngine, _ id: Int, percent: Int) throws -> Int {
        let band = try XCTUnwrap(e.businessShareBand(companyID: id, percent: percent))
        return try XCTUnwrap(e.listBusinessShare(companyID: id, percent: percent, price: band.referencePrice).listingID)
    }

    private func sale(_ e: GameEngine, _ id: Int, offer: String, share: Double, price: Double, kind: String) -> OnlineSettlement {
        let fee = SaleFee.onSale(of: price)
        return OnlineSettlement(id: "sale-" + offer, amount: 0, currency: "GBP", kind: kind, label: "Sold",
                                meta: .object(["offerID": .string(offer), "listingKey": .string(GameEngine.companyKey(seed: e.state.seed, companyID: id)), "buyer": "Ann", "name": "Cafe",
                                               "share": .number(share), "price": .number(price), "fee": .number(fee), "received": .number(price - fee), "transferTax": .number(price * 0.02)]))
    }

    private func inbox(_ e: GameEngine, titled word: String) -> String? {
        e.state.messages.first { $0.title.contains(word) }.map { $0.str("body") }
    }

    func testAListedWholeBusinessIsOfferedToTheServerWithItsSnapshot() throws {
        var (e, id) = try shop()
        XCTAssertTrue(e.businessListingsToPublish().isEmpty)
        let listing = try listWhole(&e, id)
        let offers = e.businessListingsToPublish()
        XCTAssertEqual(offers.count, 1)
        let offer = try XCTUnwrap(offers.first)
        XCTAssertEqual(offer.localListingID, listing)
        XCTAssertEqual(offer.companyKey, "seed\(e.state.seed).C\(id)")
        XCTAssertEqual(offer.share, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(offer.ask, 0)
        XCTAssertNotEqual(offer.snapshot, .null)
    }

    func testAListedShareIsOfferedWithItsPercentAndTheHoldingOnTheTable() throws {
        var (e, id) = try shop()
        _ = try listShare(&e, id, percent: 20)
        let offer = try XCTUnwrap(e.businessListingsToPublish().first)
        XCTAssertEqual(offer.share, 0.2, accuracy: 0.0001)
        XCTAssertGreaterThan(offer.ownership, 0.99)
    }

    func testAnotherPlayersBusinessAndShareAppearInMarketplaceAndBuyGoesToTheServer() throws {
        var (e, _) = try shop()
        let whole = ServerBusinessListing(id: "L1", sellerName: "Bo", name: "Bo's Bakery", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 50_000, ask: 40_000, share: 1,
                                          daysLeft: 9, snapshot: .null)
        let part = ServerBusinessListing(id: "L2", sellerName: "Cy", name: "Cy's Cafe", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 30_000, ask: 5_000, share: 0.2,
                                         daysLeft: 9, snapshot: .null)
        e.mirrorServerBusinesses([whole, part])
        let wholes = e.marketListings(kind: .wholeBusiness)
        let shares = e.marketListings(kind: .businessShare)
        let w = try XCTUnwrap(wholes.first { $0.sellerName == "Bo" })
        let s = try XCTUnwrap(shares.first { $0.sellerName == "Cy" })
        XCTAssertEqual(w.sellerKind, .player)
        XCTAssertEqual(s.sharePercent, 20)
        guard case .serverBusiness(let serverID) = e.marketBuyRoute(listingID: s.id) else { return XCTFail("a player's share is bought through the server") }
        XCTAssertEqual(serverID, "L2")
        e.mirrorServerBusinesses([])
        XCTAssertTrue(e.marketListings(kind: .businessShare).filter { $0.sellerName == "Cy" }.isEmpty)
    }

    func testABidStaysInsideHalfToOneAndAHalfOfTheValueAndCountsTheTax() throws {
        var (e, _) = try shop()
        let part = ServerBusinessListing(id: "L2", sellerName: "Cy", name: "Cy's Cafe", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 10_000, ask: 9_000, share: 0.2,
                                         daysLeft: 9, snapshot: .null, transferTaxRate: 0.04)
        e.mirrorServerBusinesses([part])
        XCTAssertNotNil(e.businessBidProblem(part, price: 4_999))
        XCTAssertNotNil(e.businessBidProblem(part, price: 15_001))
        XCTAssertNil(e.businessBidProblem(part, price: 9_000))
        e.update { s, _, _ in s.cash = 9_001 }
        XCTAssertNotNil(e.businessBidProblem(part, price: 9_000), "the price alone is covered but the tax is not")
        e.update { s, _, _ in s.cash = 9_361 }
        XCTAssertNil(e.businessBidProblem(part, price: 9_000))
        var raised = part
        raised.myBid = ServerBid(id: "o", price: 9_000)
        e.update { s, _, _ in s.cash = 1_100 }
        XCTAssertNil(e.businessBidProblem(raised, price: 10_000), "the money already held counts")
    }

    func testAHeldBusinessLeavesTheGameAtOnceAndNothingRunsWhileItIsListed() throws {
        var (e, id) = try shop()
        let listing = try listWhole(&e, id)
        e.update { s, _, _ in
            var loan = Loan(raw: [:])
            loan.id = 9001; loan.kind = "cons"; loan.name = "Test loan"; loan.balance = 50_000; loan.originalAmount = 50_000; loan.monthlyPayment = 1_000; loan.termMonths = 36
            loan.set("pb", id)
            s.loans.append(loan)
        }
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        XCTAssertFalse(e.holdListingForServer(localListingID: listing), "held once")
        XCTAssertFalse(e.state.company(id)?.status.isLive ?? true)
        XCTAssertTrue(e.isHeldForSale(companyID: id))
        XCTAssertTrue(e.businessListingsToPublish().isEmpty, "a held listing is not offered again")
        let before = try XCTUnwrap(e.state.company(id))
        for _ in 0..<(7 * 5) { _ = e.nextDay() }
        let after = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(after.activity.total, before.activity.total, "no income and no costs are booked")
        XCTAssertEqual(after.lastWeekRevenue, before.lastWeekRevenue)
        XCTAssertEqual(try XCTUnwrap(e.state.loans.first { $0.id == 9001 }).balance, 50_000, "its loan is not paid while it is listed")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testWithdrawingAHeldBusinessReturnsItExactlyAsItWas() throws {
        var (e, id) = try shop()
        let before = try XCTUnwrap(e.state.company(id))
        let listing = try listWhole(&e, id)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        XCTAssertTrue(e.releaseHeldListing(localListingID: listing))
        XCTAssertEqual(e.state.company(id)?.raw, before.raw)
        XCTAssertFalse(e.isListedInMarketplace(companyID: id))
        XCTAssertNil(e.heldListingKey(forLocal: listing))
        XCTAssertTrue(e.state.company(id)?.status.isLive ?? false)
        XCTAssertNotNil(e.listBusinessForSale(companyID: id, price: try XCTUnwrap(e.businessMarketPrice(companyID: id))).listingID)
    }

    func testAHeldShareLeavesTheOwnersTableAtOnceAndWithdrawingReturnsItExactly() throws {
        var (e, id) = try shop()
        let before = try XCTUnwrap(e.state.company(id))
        let listing = try listShare(&e, id, percent: 20)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).ownership, 80, accuracy: 0.01)
        XCTAssertTrue(e.businessListingsToPublish().isEmpty)
        XCTAssertTrue(e.releaseHeldListing(localListingID: listing))
        let after = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(CapTable.table(after), CapTable.table(before))
        XCTAssertEqual(after.ownership, before.ownership)
        XCTAssertEqual(after.status, before.status)
        XCTAssertEqual(after.activity.total, before.activity.total)
        XCTAssertFalse(e.isShareListedInMarketplace(companyID: id))
    }

    func testTheSellersGameFollowsTheServersWord() throws {
        var (e, id) = try shop()
        let listing = try listWhole(&e, id)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        let key = GameEngine.companyKey(seed: e.state.seed, companyID: id)
        XCTAssertEqual(e.reconcileHeld(with: [(key, "open")]), 0)
        XCTAssertEqual(e.reconcileHeld(with: [(key, "sold")]), 0, "a sale is booked from its settlement, never undone here")
        XCTAssertNotNil(e.heldListingKey(forLocal: listing))
        XCTAssertEqual(e.reconcileHeld(with: [(key, "withdrawn")]), 1)
        XCTAssertTrue(e.state.company(id)?.status.isLive ?? false)
        XCTAssertFalse(e.isListedInMarketplace(companyID: id))
        let again = try listWhole(&e, id)
        XCTAssertTrue(e.holdListingForServer(localListingID: again))
        XCTAssertEqual(e.reconcileHeld(with: []), 1, "a listing the server no longer knows comes back")
    }

    func testASaleIsBookedAtTheNextSyncWithTheFeeTheCapitalGainsTaxAndAnInboxMessage() throws {
        var (e, id) = try shop()
        let listing = try listWhole(&e, id)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        let cash0 = e.state.cash
        let gains0 = e.state.tax.gains
        let item = sale(e, id, offer: "o-1", share: 1, price: 40_000, kind: "company_sale")
        XCTAssertEqual(e.bookOnlineSettlements([item, item]).count, 2)
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertFalse(e.isListedInMarketplace(companyID: id))
        XCTAssertNil(e.heldListingKey(forLocal: listing))
        XCTAssertEqual(e.state.cash - cash0, (40_000 - SaleFee.onSale(of: 40_000)), accuracy: 5)
        XCTAssertGreaterThan(e.state.tax.gains, gains0)
        let body = try XCTUnwrap(inbox(e, titled: "Sold"))
        XCTAssertTrue(body.contains("Marketplace fee"), body)
        XCTAssertTrue(body.contains("Capital gains tax"), body)
        XCTAssertTrue(body.contains("transfer tax"), body)
        XCTAssertEqual(e.state.messages.filter { $0.title.hasPrefix("Sold") && $0.from == "Marketplace" }.count, 1, "booked once")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testASaleOfABusinessTheGameStillHoldsLiveIsStillCompleted() throws {
        var (e, id) = try shop()
        let cash0 = e.state.cash
        _ = e.bookOnlineSettlements([sale(e, id, offer: "o-2", share: 1, price: 40_000, kind: "company_sale")])
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertGreaterThan(e.state.cash, cash0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAShareSaleMovesTheHeldShareToTheBuyerAndPaysTheSeller() throws {
        var (e, id) = try shop()
        let listing = try listShare(&e, id, percent: 20)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        let cash0 = e.state.cash
        _ = e.bookOnlineSettlements([sale(e, id, offer: "o-3", share: 0.2, price: 5_000, kind: "company_stake_sale")])
        let table = CapTable.table(try XCTUnwrap(e.state.company(id)))
        XCTAssertEqual(table.youPct, 80, accuracy: 0.01)
        XCTAssertNil(table.holders.first { $0.name == BusinessHolds.holder }, "nothing stays held")
        XCTAssertEqual(try XCTUnwrap(table.holders.first { $0.name == "Ann" }).pct, 20, accuracy: 0.01)
        XCTAssertEqual(e.state.cash - cash0, (5_000 - SaleFee.onSale(of: 5_000)), accuracy: 5)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertNil(e.heldListingKey(forLocal: listing))
        XCTAssertFalse(e.isShareListedInMarketplace(companyID: id))
        XCTAssertNotNil(inbox(e, titled: "Sold"))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    private func settlement(_ kind: String, _ id: String, _ meta: [String: JSONValue]) -> OnlineSettlement {
        OnlineSettlement(id: id, amount: 0, currency: "GBP", kind: kind, label: kind, meta: .object(meta))
    }

    private func dressed() throws -> (GameEngine, Int) {
        var (e, id) = try shop()
        e.update { s, _, _ in
            var loan = Loan(raw: [:])
            loan.id = 9001; loan.kind = "cons"; loan.name = "Test loan"; loan.balance = 8_000; loan.originalAmount = 8_000; loan.monthlyPayment = 400; loan.termMonths = 24
            loan.set("pb", id)
            s.loans.append(loan)
            s.bills.set("tax", by: id, 700)
            s.bills.set("wages", by: id, 300)
        }
        return (e, id)
    }

    private func items(_ e: GameEngine, _ id: Int) -> [String] {
        e.state.holdings.used(by: id).map { $0.ref.kind.rawValue + " " + ($0.detail["value"]?.double ?? 0).description }.sorted()
    }

    func testTheWholeCompanyMovesToTheBuyerAndMoneyAndItemsStayEqual() throws {
        var (seller, id) = try dressed()
        let listing = try listWhole(&seller, id)
        let offer = try XCTUnwrap(seller.businessListingsToPublish().first)
        XCTAssertEqual(offer.package["debts"].double, 9_000, accuracy: 0.01)
        let had = items(seller, id)
        XCTAssertFalse(had.isEmpty)
        var buyer = try MoneyLoop.rich(seed: 33, country: "UK")
        XCTAssertTrue(seller.holdListingForServer(localListingID: listing))
        let price = 40_000.0, tax = 800.0, fee = SaleFee.onSale(of: price)
        let sellerCash = seller.state.cash, buyerCash = buyer.state.cash, live = buyer.state.companies.filter { $0.status.isLive }.count

        _ = buyer.bookOnlineSettlements([settlement("company_bid_hold", "s1", ["offerID": "o-1", "amount": .number(price + tax)])])
        XCTAssertEqual(buyerCash - buyer.state.cash, price + tax, accuracy: 0.5)
        XCTAssertEqual(buyer.state.companyBidMoneyHeld, price + tax, accuracy: 0.01)
        let purchase = settlement("company_purchase", "s3", ["offerID": "o-1", "price": .number(price), "transferTax": .number(tax), "name": "Cafe", "seller": "Bo", "package": offer.package])
        _ = buyer.bookOnlineSettlements([settlement("company_bid_release", "s2", ["offerID": "o-1", "amount": .number(price + tax)]), purchase, purchase])
        _ = seller.bookOnlineSettlements([settlement("company_sale", "s4", ["offerID": "o-1", "listingKey": .string(offer.companyKey), "buyer": "Ann", "name": "Cafe", "share": 1,
                                                                             "price": .number(price), "fee": .number(fee), "received": .number(price - fee), "package": true])])

        XCTAssertEqual(buyer.state.companyBidMoneyHeld, 0)
        XCTAssertEqual(buyerCash - buyer.state.cash, price + tax, accuracy: 1, "paid once")
        XCTAssertEqual(seller.state.cash - sellerCash, price - fee, accuracy: 1, "no debt is paid twice")
        XCTAssertEqual(buyerCash + sellerCash - buyer.state.cash - seller.state.cash, fee + tax, accuracy: 2)
        XCTAssertEqual(buyer.state.companies.filter { $0.status.isLive }.count, live + 1)
        let new = try XCTUnwrap(buyer.state.companies.last)
        XCTAssertEqual(items(buyer, new.id), had)
        XCTAssertTrue(items(seller, id).isEmpty)
        XCTAssertEqual(buyer.state.debt(onAssetsOf: new.id), 8_000, accuracy: 0.01)
        XCTAssertEqual(buyer.state.bills.owed("tax", by: new.id), 700, accuracy: 0.01)
        XCTAssertEqual(buyer.state.bills.owed("wages", by: new.id), 300, accuracy: 0.01)
        XCTAssertEqual(seller.state.debt(onAssetsOf: id), 0)
        XCTAssertEqual(seller.state.bills.totalOwed(by: id), 0)
        XCTAssertNil(seller.state.loans.first { $0.id == 9001 })
        XCTAssertEqual(seller.state.company(id)?.status, .sold)
        XCTAssertNotNil(inbox(buyer, titled: "Bought"))
        XCTAssertTrue(Ledger.gaps(buyer.state).isEmpty, "\(Ledger.gaps(buyer.state))")
        XCTAssertTrue(Ledger.gaps(seller.state).isEmpty, "\(Ledger.gaps(seller.state))")
        guard case .refused(let why) = buyer.listBusinessForSale(companyID: new.id, price: price) else { return XCTFail("sold again at once") }
        XCTAssertTrue(why.contains("14 days"), why)
        for _ in 0..<15 { _ = buyer.nextDay() }
        XCTAssertNil(CompanyPackage.resaleProblem(buyer.state, companyID: new.id))
    }

    private func sold(_ seller: inout GameEngine, _ buyer: inout GameEngine, _ id: Int, keepTeam: Bool = false) throws -> Int {
        let listing = try listWhole(&seller, id)
        let offer = try XCTUnwrap(seller.businessListingsToPublish().first)
        XCTAssertTrue(seller.holdListingForServer(localListingID: listing))
        _ = buyer.bookOnlineSettlements([settlement("company_purchase", "p9", ["offerID": "o-9", "price": 40_000, "transferTax": 800, "name": "Cafe", "seller": "Bo", "package": offer.package, "keepTeam": .bool(keepTeam)])])
        _ = seller.bookOnlineSettlements([settlement("company_sale", "s9", ["offerID": "o-9", "listingKey": .string(offer.companyKey), "buyer": "Ann", "name": "Cafe", "share": 1,
                                                                             "price": 40_000, "fee": .number(SaleFee.onSale(of: 40_000)), "received": .number(40_000 - SaleFee.onSale(of: 40_000)), "package": true])])
        return try XCTUnwrap(buyer.state.companies.last).id
    }

    func testRunningContractsMoveWithTheCompanyAndAreShownAsDebt() throws {
        var (seller, id) = try shop()
        seller.update { s, _, _ in
            s.storeContract(PaymentContract(id: 9100, subject: .premises, title: "Shop", sellerName: "Estate", lines: [ContractCostLine("price", "Price", 10_000)],
                                            startDay: s.contractDay, companyID: id))
            SupplierBook.put(&s, SupplierContract(id: 9101, companyID: id, good: GoodID(rawValue: "coffee"), source: .seller("p-x"), sellerName: "Beans", unitPrice: 5, unitsPerWeek: 10,
                                                  startWeek: s.week, endWeek: s.week + 20))
        }
        let owed = seller.state.contractDebt(ofBusiness: id)
        XCTAssertEqual(owed, 10_000 - 10_000 * 0.2, accuracy: 25)
        XCTAssertEqual(try XCTUnwrap(seller.companyWorth(companyID: id)).debts, owed, accuracy: 1)
        var buyer = try MoneyLoop.rich(seed: 33, country: "UK")
        for _ in 0..<3 { _ = buyer.nextDay() }

        var held = seller
        let listing = try listWhole(&held, id)
        XCTAssertTrue(held.holdListingForServer(localListingID: listing))
        for _ in 0..<5 { _ = held.nextDay() }
        XCTAssertEqual(held.state.contractDebt(ofBusiness: id), owed, accuracy: 0.01, "nothing is paid while it is listed")

        let suppliers = SupplierBook.contracts(seller.state, companyID: id).map(\.sellerName).sorted()
        XCTAssertTrue(suppliers.contains("Beans"))
        let new = try sold(&seller, &buyer, id)
        XCTAssertEqual(buyer.state.contractDebt(ofBusiness: new), owed, accuracy: 0.01)
        XCTAssertEqual(seller.state.contractDebt, 0, accuracy: 0.01)
        let contract = try XCTUnwrap(buyer.state.openContracts(ofBusiness: new).first)
        XCTAssertEqual(contract.companyID, new)
        XCTAssertEqual(contract.startDay, buyer.state.contractDay)
        XCTAssertEqual(SupplierBook.contracts(buyer.state, companyID: new).map(\.sellerName).sorted(), suppliers)
        XCTAssertEqual(SupplierBook.contracts(buyer.state, companyID: new).first { $0.sellerName == "Beans" }?.endWeek, buyer.state.week + 20)
        XCTAssertTrue(SupplierBook.contracts(seller.state, companyID: id).isEmpty)
        let paid = contract.paid
        _ = buyer.nextDay()
        XCTAssertGreaterThan(try XCTUnwrap(buyer.state.paymentContract(contract.id)).paid, paid)
    }

    func testAPromisedTeamCannotBeLetGoForNinetyDays() throws {
        var (seller, id) = try shop()
        var sid = 0
        seller.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var m = StaffMember(raw: [:])
            m.id = s.makeID(); m.role = "waiter"; m.monthlyWage = 2_000; m.hiredWeek = s.week - 100
            s[staffAt: i].append(m)
            var p = Person(raw: ["name": "Kit"])
            p.id = m.id; p.employerID = id
            s.people[m.id] = p
            sid = m.id
        }
        XCTAssertEqual(seller.teamPromiseDays(personID: sid), 0)
        var buyer = try MoneyLoop.rich(seed: 33, country: "UK")
        let new = try sold(&seller, &buyer, id, keepTeam: true)
        let team = buyer.state.staff(of: try XCTUnwrap(buyer.state.company(new)))
        let member = try XCTUnwrap(team.first)
        XCTAssertEqual(buyer.teamPromiseDays(personID: member.id), 90)
        XCTAssertNil(buyer.dismissStaff(companyID: new, staffID: member.id))
        XCTAssertTrue(buyer.layOffStaff(companyID: new, count: team.count).isEmpty)
        XCTAssertEqual(buyer.state.staff(of: try XCTUnwrap(buyer.state.company(new))).count, team.count)
        buyer.update { s, _, _ in s.week += 13 }
        XCTAssertEqual(buyer.teamPromiseDays(personID: member.id), 0)
        XCTAssertNotNil(buyer.dismissStaff(companyID: new, staffID: member.id))
    }

    func testEverySaleKeepsTheTeamForNinetyDaysWhateverTheBidSaid() throws {
        var (seller, id) = try shop()
        ScenarioTests.hire(&seller, id, role: "waiter")
        var buyer = try MoneyLoop.rich(seed: 33, country: "UK")
        let new = try sold(&seller, &buyer, id, keepTeam: false)
        let team = buyer.state.staff(of: try XCTUnwrap(buyer.state.company(new)))
        XCTAssertFalse(team.isEmpty)
        for member in team { XCTAssertEqual(buyer.teamPromiseDays(personID: member.id), 90) }
        XCTAssertTrue(buyer.layOffStaff(companyID: new, count: team.count).isEmpty)
    }

    func testThePromiseFollowsTheCompanyWhenItIsSoldOn() throws {
        var (first, id) = try shop()
        ScenarioTests.hire(&first, id, role: "waiter")
        var second = try MoneyLoop.rich(seed: 33, country: "UK")
        let bought = try sold(&first, &second, id)
        second.update { s, _, _ in s.week += 2 }
        var third = try MoneyLoop.rich(seed: 44, country: "UK")
        let again = try sold(&second, &third, bought)
        let team = third.state.staff(of: try XCTUnwrap(third.state.company(again)))
        XCTAssertFalse(team.isEmpty)
        for member in team { XCTAssertEqual(third.teamPromiseDays(personID: member.id), 90) }
        XCTAssertNotNil(third.windUpRefusal(companyID: again))
    }

    func testABoughtShareIsRecordedOnceInTheBuyersHoldings() throws {
        var (e, _) = try shop()
        let bought = settlement("company_stake_purchase", "st-9", ["offerID": "o-4", "price": 5_000, "transferTax": 100, "name": "Cy's Cafe", "seller": "Cy", "share": 0.2])
        let cash0 = e.state.cash
        XCTAssertEqual(e.bookOnlineSettlements([bought, bought]).count, 2)
        _ = e.bookOnlineSettlements([bought])
        XCTAssertEqual(PlayerStakes.all(e.state).map { $0.company }, ["Cy's Cafe"])
        XCTAssertEqual(cash0 - e.state.cash, 5_100, accuracy: 5)
    }

    func testABuyerGetsTheBusinessAtOnceAndTheLaterSettlementDoesNotAddItAgain() throws {
        var (seller, id) = try shop()
        _ = try listWhole(&seller, id)
        let offer = try XCTUnwrap(seller.businessListingsToPublish().first)
        var buyer = try MoneyLoop.rich(seed: 33, country: "UK")
        let meta: [String: JSONValue] = ["offerID": "o-9", "price": 40_000, "transferTax": 800, "name": "Cafe", "seller": "Bo", "package": offer.package]
        let before = buyer.state.companies.filter { $0.status.isLive }.count
        _ = buyer.bookOnlineSettlements([settlement("company_purchase", "st-9", meta)])
        XCTAssertEqual(buyer.state.companies.filter { $0.status.isLive }.count, before + 1)
        func paid(_ word: String) -> Double { -buyer.state.statement.filter { $0.label.contains(word) }.reduce(0) { $0 + $1.amount } }
        XCTAssertEqual(paid("Transfer tax"), 800, accuracy: 5)
        XCTAssertEqual(paid("Purchase of"), 40_000, accuracy: 5)
        _ = buyer.bookOnlineSettlements([settlement("company_purchase", "st-10", meta)])
        XCTAssertEqual(buyer.state.companies.filter { $0.status.isLive }.count, before + 1, "one business for one purchase")
        XCTAssertEqual(paid("Transfer tax"), 800, accuracy: 5, "paid once")
        XCTAssertEqual(paid("Purchase of"), 40_000, accuracy: 5, "paid once")
        let body = try XCTUnwrap(inbox(buyer, titled: "Bought"))
        XCTAssertTrue(body.contains("Transfer tax"), body)
        XCTAssertTrue(Ledger.gaps(buyer.state).isEmpty, "\(Ledger.gaps(buyer.state))")
    }

    func testABuyerWithoutTheCashIsRefusedBeforeAnythingIsSent() throws {
        var (e, _) = try shop()
        let dear = ServerBusinessListing(id: "L9", sellerName: "Di", name: "Di's Diner", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: e.state.cash * 4, ask: e.state.cash * 3, share: 0.2,
                                         daysLeft: 9, snapshot: .null)
        e.mirrorServerBusinesses([dear])
        let row = try XCTUnwrap(e.marketListings(kind: .businessShare).first)
        XCTAssertNotNil(e.businessBidProblem(dear, price: e.state.cash * 3))
        e.update { s, _, _ in s.cash = 1 }
        XCTAssertNotNil(e.businessBidProblem(dear, price: dear.value * ServerBusinessListing.lowestShare))
        XCTAssertNotNil(row)
    }

    func testTheBuySheetShowsTheTransferTaxAndTheTotalIncludesIt() throws {
        var (e, _) = try shop()
        let part = ServerBusinessListing(id: "L2", sellerName: "Cy", name: "Cy's Cafe", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 8_000, ask: 5_000, share: 0.2,
                                         daysLeft: 9, snapshot: .null, transferTaxRate: 0.04)
        e.mirrorServerBusinesses([part])
        let row = try XCTUnwrap(e.marketListings(kind: .businessShare).first)
        let quote = try XCTUnwrap(e.marketBuyQuote(listingID: row.id))
        XCTAssertEqual(quote.transferTaxRate, 0.04, accuracy: 0.0001)
        XCTAssertEqual(quote.transferTax, quote.goodsPrice * 0.04, accuracy: 0.01)
        XCTAssertEqual(quote.total, quote.goodsPrice + quote.transferTax, accuracy: 0.01)
        e.update { s, _, _ in Ledger.set(&s, to: quote.goodsPrice + 1) }
        XCTAssertNotNil(e.businessBidProblem(part, price: quote.goodsPrice), "the price alone is covered but the tax is not")
        e.update { s, _, _ in Ledger.set(&s, to: quote.total + 1) }
        XCTAssertNil(e.businessBidProblem(part, price: quote.goodsPrice))
    }

    func testABidReleasedGivesTheMoneyBack() throws {
        var (e, _) = try shop()
        let cash0 = e.state.cash
        _ = e.bookOnlineSettlements([settlement("company_bid_hold", "h", ["offerID": "o-2", "amount": 500])])
        _ = e.bookOnlineSettlements([settlement("company_bid_release", "r", ["offerID": "o-2", "amount": 500])])
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.5)
        XCTAssertEqual(e.state.companyBidMoneyHeld, 0)
    }

    func testARestoredSaveCannotBringASoldCompanyBack() throws {
        var (e, id) = try dressed()
        let restored = e
        let listing = try listWhole(&e, id)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        let key = GameEngine.companyKey(seed: e.state.seed, companyID: id)
        var old = restored
        let company = try XCTUnwrap(old.state.company(id))
        let row = ServerMyListing(key: key, status: "sold", name: company.name, tradeID: company.type, soldFor: 40_000)
        let cash0 = old.state.cash
        XCTAssertEqual(old.dropSoldCompanies([row]), 1)
        XCTAssertEqual(old.dropSoldCompanies([row]), 0)
        XCTAssertEqual(old.state.company(id)?.status, .sold)
        XCTAssertEqual(old.state.cash, cash0, "the money comes from the server, not twice")
        XCTAssertTrue(items(old, id).isEmpty)
        XCTAssertNil(old.state.loans.first { $0.id == 9001 })
        XCTAssertTrue(old.businessListingsToPublish().isEmpty)
    }

    func testTheValueSentToTheServerHasItsPartsEvenWhileTheCompanyIsHeld() throws {
        var (e, id) = try dressed()
        func record(_ e: GameEngine) throws -> AccountHolding { try XCTUnwrap(e.accountHoldings().first { $0.kind == ServerValuationRules.recordKind && $0.id == id }) }
        let before = try record(e)
        XCTAssertEqual(before.debts ?? 0, 9_000, accuracy: 0.01)
        XCTAssertGreaterThan(before.earnings ?? 0, 0)
        let listing = try listWhole(&e, id)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        XCTAssertEqual(try record(e), before)
    }

    func testTheSellerPaysCapitalGainsOnTheProfitAndTheBuyerPaysTheTransferTax() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].injectedCapital = 10_000 }
        let quote = try XCTUnwrap(e.businessSaleQuote(companyID: id, percent: nil, price: 40_000))
        XCTAssertEqual(quote.fee, SaleFee.onSale(of: 40_000), accuracy: 0.001)
        XCTAssertEqual(quote.feeRate, 0.03, accuracy: 0.0001)
        let rate = e.context.homeCountry(e.state).capitalGainsTax
        XCTAssertEqual(quote.capitalGainsRate, rate, accuracy: 0.0001)
        XCTAssertGreaterThan(quote.profit, 0)
        XCTAssertLessThanOrEqual(quote.profit, 40_000 - quote.fee - 10_000 + 0.01)
        XCTAssertEqual(quote.capitalGainsTax, quote.profit * rate, accuracy: 0.01)
        XCTAssertEqual(quote.youKeepAfterTax, quote.youReceive - quote.capitalGainsTax, accuracy: 0.01)
        XCTAssertEqual(quote.buyerTransferTaxRate, 0.02, accuracy: 0.0001)
        XCTAssertEqual(quote.buyerTransferTax, 800, accuracy: 0.01)
        let loss = try XCTUnwrap(e.businessSaleQuote(companyID: id, percent: nil, price: 100))
        XCTAssertEqual(loss.capitalGainsTax, 0, "no profit, no tax")
    }

    func testNoLocalBuyerTouchesAHeldBusiness() throws {
        var (e, id) = try shop()
        let value = CompanySale.estimatedValue(e.state, companyID: id, data: e.data)
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        let price = min(reference * 2, value * 0.5)
        guard price >= reference * 0.5 else { throw XCTSkip("the market band does not reach half of the company's value") }
        let listing = try XCTUnwrap(e.listBusinessForSale(companyID: id, price: price).listingID)
        XCTAssertTrue(e.holdListingForServer(localListingID: listing))
        for _ in 0..<(12 * 7) { _ = e.nextDay() }
        XCTAssertTrue(e.isHeldForSale(companyID: id))
        XCTAssertEqual(e.heldListingKey(forLocal: listing), GameEngine.companyKey(seed: e.state.seed, companyID: id))
    }

    func testABusinessListedUnderTheOldFlowIsUnlistedAndStaysWithItsOwner() throws {
        var (e, id) = try shop()
        let whole = try listWhole(&e, id)
        var (f, shareID) = try shop(seed: 22)
        let part = try listShare(&f, shareID, percent: 20)
        XCTAssertNotNil(whole)
        XCTAssertNotNil(part)
        for engine in [e, f] {
            var json = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(engine.state)).object as [String: JSONValue]?)
            json[StateKey.onlineSettlements] = .object(["releases": .object(["o-1": .bool(true)]), "booked": .array([.string("a")])])
            let step = try XCTUnwrap(SaveMigrations.steps.first { $0.name == "unlist-business-sales" })
            let migrated = step.apply(json)
            let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(migrated)))
            XCTAssertTrue(back.marketWorld.market.listings.filter { $0.kind == .wholeBusiness || $0.kind == .businessShare }.isEmpty)
            XCTAssertTrue(back.marketWorld.businessListings.isEmpty)
            XCTAssertNil((back.rest[StateKey.onlineSettlements] ?? .null)["releases"].object["o-1"])
            XCTAssertEqual((back.rest[StateKey.onlineSettlements] ?? .null)["booked"].array.count, 1)
            for company in engine.state.companies where company.status.isLive {
                XCTAssertEqual(back.company(company.id)?.status, company.status)
                XCTAssertEqual(back.company(company.id)?.ownership, company.ownership)
            }
            XCTAssertEqual(back.cash, engine.state.cash)
        }
    }

    func testTheSaveVersionCountsTheUnlistStep() {
        XCTAssertTrue(SaveMigrations.steps.contains { $0.name == "unlist-business-sales" })
        XCTAssertEqual(NativeSaveFormat.currentVersion, NativeSaveFormat.baseVersion + SaveMigrations.steps.count)
    }
}
