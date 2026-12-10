import XCTest
import GameCore
import Finance
import Simulation
@testable import Businesses

final class SalesDeskTests: XCTestCase {
    private func request(_ id: String, buyer: String, qty: Int, price: Double, week: Int = 1) -> DeskRequest {
        DeskRequest(id: id, buyerKey: buyer, buyerName: buyer, product: "parts", quantity: qty, offered: price, receivedWeek: week)
    }

    func testManagerAcceptsWhatTheOutputCoversAndDeclinesTheRest() {
        XCTAssertEqual(SalesDesk.managerAnswer(request("a", buyer: "x", qty: 11, price: 100), room: 10), .decline)
        XCTAssertEqual(SalesDesk.managerAnswer(request("b", buyer: "x", qty: 10, price: 100), room: 10), .accept)
    }

    func testRulesAreClamped() {
        XCTAssertEqual(DeskRules(maxBuyerShare: 0).maxBuyerShare, 0.1)
        XCTAssertEqual(DeskRules(maxBuyerShare: 3).maxBuyerShare, 1)
    }

    func testRequestRoundTripsThroughJSON() {
        let r = DeskRequest(id: "7-1", buyerKey: "k", buyerName: "Shop", buyerCompanyID: 3, product: "parts", quantity: 12, offered: 9.5, generosity: .generous,
                            receivedWeek: 4, startWeek: 5, endWeek: nil, status: .accepted)
        XCTAssertEqual(DeskRequest(json: r.json), r)
    }

    func testOwnerCanOverrideTheManagersDecision() {
        var r = request("a", buyer: "x", qty: 5, price: 10)
        r.managedWeek = 3
        XCTAssertTrue(r.managerDecision(week: 4))
        XCTAssertFalse(r.managerDecision(week: 6))
    }

    private func factory() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 400_000_000, why: "Test funds")
            guard case .success(let i) = CompanySetup.create(&s, tradeID: "factory", cityID: s.player.cityID, data: data, context: ctx) else { return }
            let est = CompanySetup.estimate(tradeID: "factory", cityID: s.player.cityID, size: 1, state: s, data: data)
            _ = Payments.injectCash(&s, companyID: i, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: i, data: data)
            id = i
        }
        XCTAssertNotEqual(id, 0)
        for _ in 0..<(8 * 7) { e.nextDay() }
        return (e, id)
    }

    private func setProduction(_ e: inout GameEngine, _ id: Int, capacity: Double, revenue: Double) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var week = s.companies[i].value("lastW")
            week["cap"] = .number(capacity)
            week["rev"] = .number(revenue)
            s.companies[i].set("lastW", week)
        }
    }

    private func listed(_ e: inout GameEngine, _ id: Int, capacity: Double = 400) throws -> DeskProduct {
        setProduction(&e, id, capacity: capacity, revenue: 0)
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        XCTAssertEqual(e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice), .done)
        return try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
    }

    private func offer(_ id: String, _ product: DeskProduct, quantity: Int = 1, generosity: SupplyGenerosity = .normal) -> DeskIncoming {
        DeskIncoming(id: id, kind: .supply, buyerKey: "u1:own.4", buyerName: "Far Shop", product: product.id, quantity: quantity, price: 1, generosity: generosity)
    }

    func testPriceListDrivesPublishedOffers() throws {
        var (e, id) = try factory()
        setProduction(&e, id, capacity: 400, revenue: 0)
        XCTAssertTrue(e.ownSupplyOffers.filter { $0.companyID == id }.isEmpty)
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        XCTAssertNil(product.listPrice)
        XCTAssertEqual(e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice), .done)
        XCTAssertEqual(e.ownSupplyOffers.filter { $0.companyID == id }.map { $0.lineID }, [product.id])
        e.removeDeskPrice(companyID: id, product: product.id)
        XCTAssertTrue(e.ownSupplyOffers.filter { $0.companyID == id }.isEmpty)
    }

    func testPublishedOfferCarriesTheListPrice() throws {
        var (e, id) = try factory()
        setProduction(&e, id, capacity: 400, revenue: 0)
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        let rate = try XCTUnwrap(e.state.company(id).map { e.currency(for: $0).rate })
        let listed = product.referencePrice * 0.9
        XCTAssertEqual(e.setDeskPrice(companyID: id, product: product.id, price: listed), .done)
        let own = try XCTUnwrap(e.ownSupplyOffers.first { $0.companyID == id })
        XCTAssertEqual(own.unitValue, (listed / rate * 100).rounded() / 100, accuracy: 0.01)
    }

    func testPriceOutsideTheBandIsRefused() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        if case .refused = e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice * 5) {} else { XCTFail("expected refusal") }
        if case .refused = e.setDeskPrice(companyID: id, product: "nonsense", price: 10) {} else { XCTFail("expected refusal") }
    }

    func testOutputFollowsProductionCapacityNotRevenue() throws {
        var (e, id) = try factory()
        setProduction(&e, id, capacity: 1, revenue: 0)
        let small = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first?.weeklyOutput)
        setProduction(&e, id, capacity: 1, revenue: 9_000_000)
        XCTAssertEqual(e.salesDesk(companyID: id)?.products.first?.weeklyOutput, small, "revenue does not move the output")
        setProduction(&e, id, capacity: 3, revenue: 0)
        let large = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first?.weeklyOutput)
        XCTAssertGreaterThan(large, small)
    }

    func testManagerMustBeAnEmployeeOfTheCompany() throws {
        var (e, id) = try factory()
        XCTAssertEqual(e.setDeskManager(companyID: id, personID: -123456), .refused("Hire this person into the company first."))
    }

    func testARequestAsksAtTheSuppliersOwnPriceWithAcceptOrDecline() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        let rid = try XCTUnwrap(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, quantity: 24, generosity: .normal)))
        let r = try XCTUnwrap(e.deskRequest(companyID: id, requestID: rid))
        XCTAssertEqual(r.unitPrice, product.listPrice, "the buyer cannot set the price")
        XCTAssertEqual(r.generosity, .normal)
        let message = try XCTUnwrap(e.state.inbox.first { $0.actionID == SalesDesk.action && $0.companyID == id })
        XCTAssertEqual(message.status, "open")
        XCTAssertEqual(message.options.count, 2)
        XCTAssertTrue(message.title.hasPrefix("Far Shop asks you for about 24 "))
        XCTAssertTrue(message.title.hasSuffix(" a week at your price, Normal orders"))
        XCTAssertTrue(e.answerDecision(messageID: message.id, option: 0).applied)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: rid)?.status, .accepted)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept])
    }

    func testAcceptingStartsAnOpenEndedSupplyThatUsesUpTheOutput() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        let all = product.weeklyOutput
        XCTAssertGreaterThan(all, 1)
        let week = e.state.week
        XCTAssertEqual(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, quantity: all - 1)), "srv-1")
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-1"), .done)
        let signed = try XCTUnwrap(e.deskRequest(companyID: id, requestID: "srv-1"))
        XCTAssertEqual(signed.status, .accepted)
        XCTAssertEqual(signed.startWeek, week)
        XCTAssertNil(signed.endWeek, "no end date")
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept])
        let after = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        XCTAssertEqual(after.committed, all - 1)
        XCTAssertEqual(after.free, 1)
        XCTAssertEqual(e.salesDesk(companyID: id)?.freeUnits, 1)
        for _ in 0..<(20 * 7) { e.nextDay() }
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.status, .accepted, "it runs until one side ends it")
    }

    func testTheSupplierCanEndARunningSupplyAndItsNewPriceReachesEveryBuyer() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, quantity: 2)))
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-1"), .done)
        let newPrice = (product.referencePrice * 1.2).rounded()
        XCTAssertEqual(e.setDeskPrice(companyID: id, product: product.id, price: newPrice), .done)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.unitPrice, newPrice)
        XCTAssertEqual(e.endDeskSupply(companyID: id, requestID: "srv-1"), .done)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.status, .ended)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept, .end])
        XCTAssertEqual(e.salesDesk(companyID: id)?.products.first?.committed, 0)
        XCTAssertEqual(e.endDeskSupply(companyID: id, requestID: "srv-1"), .refused("That supply is not running."))
    }

    func testAnOfferLargerThanTheFreeOutputCannotBeAccepted() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, quantity: product.weeklyOutput + 1)))
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-1"), .refused("There is no room for that many units a week."))
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.status, .open)
        XCTAssertTrue(e.deskReplies.isEmpty)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-2", product, quantity: product.weeklyOutput)))
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-2"), .done)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-3", product, quantity: 1)))
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-3"), .refused("There is no room for that many units a week."))
    }

    func testDeclinedOfferSendsTheRefusalAndClosesTheDecision() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product)))
        XCTAssertEqual(e.declineDeskRequest(companyID: id, requestID: "srv-1"), .done)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.decline])
        XCTAssertEqual(e.state.inbox.first { $0.actionID == SalesDesk.action && $0.companyID == id }?.status, "done")
    }

    func testTheSameServerOfferIsTakenOnce() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertEqual(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product)), "srv-1")
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product)))
    }

    func testAnOfferNeedsAListedPriceAndSaneTerms() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product)), "nothing is listed yet")
        let listedProduct = try listed(&e, id)
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-4", listedProduct, quantity: 0)))
        XCTAssertTrue(e.deskReplies.isEmpty)
    }

    func testUnansweredOffersLapse() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product)))
        for _ in 0..<(3 * 7) { e.nextDay() }
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.status, .lapsed)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.decline])
    }

    func testTheManagerAcceptsWhatFitsAndDeclinesTheRest() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        var pid = 0
        e.update { s, d, _ in pid = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: d).id }
        let wage = try XCTUnwrap(e.state.people[pid]?.askingMonthlyWage)
        XCTAssertEqual(e.hire(personID: pid, companyID: id, monthlyWage: wage * 1.2, terms: Hiring.Terms()), .ok)
        XCTAssertEqual(e.setDeskManager(companyID: id, personID: pid), .done)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("fits", product, quantity: 1)))
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("huge", product, quantity: SalesDesk.maxWeeklyUnits)))
        for _ in 0..<7 { e.nextDay() }
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "fits")?.status, .accepted)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "huge")?.status, .declined)
        XCTAssertEqual(Set(e.deskReplies.map { $0.requestID + ":" + $0.reply.word }), ["fits:accept", "huge:decline"])
    }

    func testTheServerClosingAnOfferSendsNothingBack() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-3", product)))
        XCTAssertTrue(e.closeDeskRequest(companyID: id, requestID: "srv-3"))
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-3")?.status, .declined)
        XCTAssertTrue(e.deskReplies.isEmpty)
        e.clearDeskReplies(e.deskReplies)
    }

    func testACounterFromAnotherSellerReachesTheBuyerAsADecision() throws {
        var (e, id) = try factory()
        XCTAssertTrue(e.receiveDeskCounter(companyID: id, requestID: "srv-2", seller: "Mill Co", product: "Flour", quantity: 4, price: 120))
        XCTAssertFalse(e.receiveDeskCounter(companyID: id, requestID: "srv-2", seller: "Mill Co", product: "Flour", quantity: 4, price: 120))
        let m = try XCTUnwrap(e.state.inbox.first { $0.actionID == SalesDesk.counterAction && $0.companyID == id })
        XCTAssertTrue(e.answerDecision(messageID: m.id, option: 0).applied)
        XCTAssertEqual(e.deskReplies, [DeskReplyItem(requestID: "srv-2", reply: .take)])
    }

    func testLastWeeksSalesCountOnlyContractsRunningThen() throws {
        var s = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3).state
        s.week = 10
        var a = request("a", buyer: "x", qty: 10, price: 8)
        a.status = .accepted
        a.startWeek = 8
        var b = request("b", buyer: "y", qty: 30, price: 12)
        b.status = .accepted
        b.startWeek = 9
        var c = request("c", buyer: "z", qty: 50, price: 99)
        c.status = .ended
        c.startWeek = 2
        c.endWeek = 9
        var d = request("d", buyer: "w", qty: 70, price: 99)
        d.status = .accepted
        d.startWeek = 10
        let desk: JSONValue = .object(["reqs": .array([a, b, c, d].map { $0.json })])
        s.rest["desk"] = .object(["1": desk])
        let sold = SalesDesk.soldLastWeek(s, companyID: 1, product: "parts")
        XCTAssertEqual(sold.units, 40)
        XCTAssertEqual(sold.unitPrice ?? 0, 11, accuracy: 0.001)
        XCTAssertEqual(SalesDesk.soldLastWeek(s, companyID: 1, product: "other").unitPrice, nil)
    }
}
