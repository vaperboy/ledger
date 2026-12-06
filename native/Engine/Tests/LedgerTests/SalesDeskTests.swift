import XCTest
import GameCore
import Finance
import Simulation
@testable import Businesses

final class SalesDeskTests: XCTestCase {
    private func request(_ id: String, buyer: String, qty: Int, price: Double, weeks: Int = 8, week: Int = 1) -> DeskRequest {
        DeskRequest(id: id, buyerKey: buyer, buyerName: buyer, product: "parts", quantity: qty, offered: price, weeks: weeks, receivedWeek: week)
    }

    func testManagerAcceptsAtOrAboveTheMinimumPrice() {
        let r = request("a", buyer: "x", qty: 10, price: 90)
        XCTAssertEqual(SalesDesk.managerAnswer(r, listPrice: 100, rules: DeskRules(minPriceShare: 0.9), room: 10), .accept)
    }

    func testManagerCountersJustBelowTheMinimumAndDeclinesFarBelow() {
        let rules = DeskRules(minPriceShare: 0.9)
        XCTAssertEqual(SalesDesk.managerAnswer(request("a", buyer: "x", qty: 10, price: 80), listPrice: 100, rules: rules, room: 10), .counter(90))
        XCTAssertEqual(SalesDesk.managerAnswer(request("b", buyer: "x", qty: 10, price: 50), listPrice: 100, rules: rules, room: 10), .decline)
    }

    func testManagerGivesPriorityBuyersAnAllowance() {
        let rules = DeskRules(minPriceShare: 0.9, priorityBuyers: ["x"])
        XCTAssertEqual(SalesDesk.managerAnswer(request("a", buyer: "x", qty: 10, price: 86), listPrice: 100, rules: rules, room: 10), .accept)
        XCTAssertEqual(SalesDesk.managerAnswer(request("b", buyer: "y", qty: 10, price: 86), listPrice: 100, rules: rules, room: 10), .counter(90))
    }

    func testManagerDeclinesWhatTheOutputCannotCover() {
        XCTAssertEqual(SalesDesk.managerAnswer(request("a", buyer: "x", qty: 11, price: 100), listPrice: 100, rules: DeskRules(), room: 10), .decline)
        XCTAssertEqual(SalesDesk.managerAnswer(request("b", buyer: "x", qty: 10, price: 100), listPrice: 100, rules: DeskRules(), room: 10), .accept)
    }

    func testRulesAreClamped() {
        let r = DeskRules(minPriceShare: 9, maxBuyerShare: 0)
        XCTAssertEqual(r.minPriceShare, 1.5)
        XCTAssertEqual(r.maxBuyerShare, 0.1)
    }

    func testRequestRoundTripsThroughJSON() {
        let r = DeskRequest(id: "7-1", buyerKey: "k", buyerName: "Shop", buyerCompanyID: 3, product: "parts", quantity: 12, offered: 9.5, counter: 11, weeks: 8,
                            receivedWeek: 4, endWeek: 12, status: .countered)
        XCTAssertEqual(DeskRequest(json: r.json), r)
    }

    func testOwnerCanOverrideTheManagersDecision() {
        var r = request("a", buyer: "x", qty: 5, price: 10)
        r.managedWeek = 3
        XCTAssertTrue(r.managerDecision(week: 4))
        XCTAssertFalse(r.managerDecision(week: 6))
    }

    private func factory() throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, .me, 400_000_000, why: "Test funds")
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

    private func offer(_ id: String, _ product: DeskProduct, quantity: Int = 1, price: Double? = nil, weeks: Int = 8) -> DeskIncoming {
        DeskIncoming(id: id, kind: .supply, buyerKey: "u1:own.4", buyerName: "Far Shop", product: product.id, quantity: quantity, price: price ?? (product.listPrice ?? product.referencePrice), weeks: weeks)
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

    func testReceivedOfferPostsOneDecisionAndAnsweringCountersIt() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        let rid = try XCTUnwrap(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, price: product.referencePrice * 0.6)))
        let message = try XCTUnwrap(e.state.inbox.first { $0.actionID == SalesDesk.action && $0.companyID == id })
        XCTAssertEqual(message.status, "open")
        XCTAssertEqual(message.options.count, 3)
        XCTAssertTrue(e.answerDecision(messageID: message.id, option: 1).applied)
        XCTAssertEqual(SalesDesk.requests(e.state, companyID: id).first { $0.id == rid }?.status, .countered)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.counter(product.listPrice ?? 0)])
    }

    func testAcceptingSignsTheOfferForItsLengthAndUsesUpTheOutput() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        let all = product.weeklyOutput
        XCTAssertGreaterThan(all, 1)
        let week = e.state.week
        XCTAssertEqual(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, quantity: all - 1, weeks: 6)), "srv-1")
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-1"), .done)
        let signed = try XCTUnwrap(e.deskRequest(companyID: id, requestID: "srv-1"))
        XCTAssertEqual(signed.status, .accepted)
        XCTAssertEqual(signed.endWeek, week + 6)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept])
        let after = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        XCTAssertEqual(after.committed, all - 1)
        XCTAssertEqual(after.free, 1)
        XCTAssertEqual(e.salesDesk(companyID: id)?.freeUnits, 1)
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

    func testCounteredOfferIsSignedWhenTheBuyerTakesIt() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product, price: product.referencePrice * 0.7)))
        XCTAssertEqual(e.counterDeskRequest(companyID: id, requestID: "srv-1", price: product.referencePrice), .done)
        XCTAssertEqual(e.answerDeskCounter(companyID: id, requestID: "srv-1", accept: true), .done)
        let signed = try XCTUnwrap(e.deskRequest(companyID: id, requestID: "srv-1"))
        XCTAssertEqual(signed.status, .accepted)
        XCTAssertEqual(signed.unitPrice, product.referencePrice.rounded())
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-2", product)))
        XCTAssertEqual(e.counterDeskRequest(companyID: id, requestID: "srv-2", price: product.referencePrice), .done)
        XCTAssertEqual(e.answerDeskCounter(companyID: id, requestID: "srv-2", accept: false), .done)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-2")?.status, .declined)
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
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-2", listedProduct, weeks: 0)))
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-3", listedProduct, weeks: 157)))
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-4", listedProduct, quantity: 0)))
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: offer("srv-5", listedProduct, price: 0)))
        XCTAssertTrue(e.deskReplies.isEmpty)
    }

    func testUnansweredOffersLapseAndSignedOnesEndWithTheirLength() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-1", product)))
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("srv-2", product, weeks: 1)))
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-2"), .done)
        for _ in 0..<(3 * 7) { e.nextDay() }
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.status, .lapsed)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-2")?.status, .ended)
        XCTAssertEqual(e.salesDesk(companyID: id)?.products.first?.committed, 0)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept, .decline])
    }

    func testTheManagerAnswersOpenOffersByTheRules() throws {
        var (e, id) = try factory()
        let product = try listed(&e, id)
        var pid = 0
        e.update { s, d, _ in pid = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: d).id }
        let wage = try XCTUnwrap(e.state.people[pid]?.askingMonthlyWage)
        XCTAssertEqual(e.hire(personID: pid, companyID: id, monthlyWage: wage * 1.2, terms: Hiring.Terms()), .ok)
        XCTAssertEqual(e.setDeskManager(companyID: id, personID: pid), .done)
        XCTAssertEqual(e.setDeskRules(companyID: id, rules: DeskRules(minPriceShare: 0.9)), .done)
        let list = try XCTUnwrap(product.listPrice)
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("fair", product, price: list * 0.95)))
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("near", product, price: list * 0.8)))
        XCTAssertNotNil(e.receiveDeskRequest(companyID: id, request: offer("low", product, price: list * 0.4)))
        for _ in 0..<7 { e.nextDay() }
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "fair")?.status, .accepted)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "near")?.status, .countered)
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "near")?.counter, (list * 0.9).rounded(.up))
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "low")?.status, .declined)
        XCTAssertEqual(Set(e.deskReplies.map { $0.requestID + ":" + $0.reply.word }), ["fair:accept", "near:counter", "low:decline"])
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
        var s = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 3).state
        s.week = 10
        var a = request("a", buyer: "x", qty: 10, price: 8, weeks: 4)
        a.status = .accepted
        a.endWeek = 12
        var b = request("b", buyer: "y", qty: 30, price: 12, weeks: 4)
        b.status = .accepted
        b.endWeek = 13
        var c = request("c", buyer: "z", qty: 50, price: 99, weeks: 4)
        c.status = .accepted
        c.endWeek = 9
        let d: JSONValue = .object(["reqs": .array([a, b, c].map { $0.json })])
        s.rest["desk"] = .object(["1": d])
        let sold = SalesDesk.soldLastWeek(s, companyID: 1, product: "parts")
        XCTAssertEqual(sold.units, 40)
        XCTAssertEqual(sold.unitPrice ?? 0, 11, accuracy: 0.001)
        XCTAssertEqual(SalesDesk.soldLastWeek(s, companyID: 1, product: "other").unitPrice, nil)
    }
}
