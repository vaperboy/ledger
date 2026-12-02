import XCTest
import GameCore
import Finance
import Simulation
@testable import Businesses

final class SalesDeskTests: XCTestCase {
    private func request(_ id: String, buyer: String, qty: Int, price: Double, week: Int = 1) -> DeskRequest {
        DeskRequest(id: id, buyerKey: buyer, buyerName: buyer, product: "parts", quantity: qty, offered: price, deliveryWeeks: 1, receivedWeek: week, status: .accepted)
    }

    func testAllocationGivesEveryoneTheirQuantityWhenStockCovers() {
        let given = SalesDesk.allocate([request("a", buyer: "x", qty: 40, price: 10), request("b", buyer: "y", qty: 50, price: 12)], stock: 100, rules: DeskRules())
        XCTAssertEqual(given["a"], 40)
        XCTAssertEqual(given["b"], 50)
    }

    func testAllocationServesHigherPriceFirstWhenShort() {
        let given = SalesDesk.allocate([request("a", buyer: "x", qty: 60, price: 10), request("b", buyer: "y", qty: 60, price: 12)], stock: 80, rules: DeskRules())
        XCTAssertEqual(given["b"], 60)
        XCTAssertEqual(given["a"], 20)
    }

    func testAllocationServesPriorityBuyerBeforePrice() {
        let rules = DeskRules(priorityBuyers: ["x"])
        let given = SalesDesk.allocate([request("a", buyer: "x", qty: 60, price: 8), request("b", buyer: "y", qty: 60, price: 12)], stock: 80, rules: rules)
        XCTAssertEqual(given["a"], 60)
        XCTAssertEqual(given["b"], 20)
    }

    func testAllocationCapsOneBuyerShareWhenShort() {
        let rules = DeskRules(maxBuyerShare: 0.5)
        let given = SalesDesk.allocate([request("a", buyer: "x", qty: 90, price: 12), request("b", buyer: "y", qty: 90, price: 10)], stock: 100, rules: rules)
        XCTAssertEqual(given["a"], 50)
        XCTAssertEqual(given["b"], 50)
    }

    func testAllocationGivesNothingWithoutStock() {
        XCTAssertEqual(SalesDesk.allocate([request("a", buyer: "x", qty: 10, price: 10)], stock: 0, rules: DeskRules())["a"], 0)
    }

    func testManagerAcceptsAtOrAboveTheMinimumPrice() {
        let r = request("a", buyer: "x", qty: 10, price: 90)
        XCTAssertEqual(SalesDesk.managerAnswer(r, listPrice: 100, rules: DeskRules(minPriceShare: 0.9)), .accept)
    }

    func testManagerCountersJustBelowTheMinimumAndDeclinesFarBelow() {
        let rules = DeskRules(minPriceShare: 0.9)
        XCTAssertEqual(SalesDesk.managerAnswer(request("a", buyer: "x", qty: 10, price: 80), listPrice: 100, rules: rules), .counter(90))
        XCTAssertEqual(SalesDesk.managerAnswer(request("b", buyer: "x", qty: 10, price: 50), listPrice: 100, rules: rules), .decline)
    }

    func testManagerGivesPriorityBuyersAnAllowance() {
        let rules = DeskRules(minPriceShare: 0.9, priorityBuyers: ["x"])
        XCTAssertEqual(SalesDesk.managerAnswer(request("a", buyer: "x", qty: 10, price: 86), listPrice: 100, rules: rules), .accept)
        XCTAssertEqual(SalesDesk.managerAnswer(request("b", buyer: "y", qty: 10, price: 86), listPrice: 100, rules: rules), .counter(90))
    }

    func testRulesAreClamped() {
        let r = DeskRules(minPriceShare: 9, maxBuyerShare: 0)
        XCTAssertEqual(r.minPriceShare, 1.5)
        XCTAssertEqual(r.maxBuyerShare, 0.1)
    }

    func testRequestRoundTripsThroughJSON() {
        let r = DeskRequest(id: "7-1", buyerKey: "k", buyerName: "Shop", buyerCompanyID: 3, product: "parts", quantity: 12, offered: 9.5, counter: 11, deliveryWeeks: 2,
                            receivedWeek: 4, dueWeek: 6, allocated: 8, status: .countered)
        XCTAssertEqual(DeskRequest(json: r.json), r)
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

    func testPriceListDrivesPublishedOffers() throws {
        var (e, id) = try factory()
        XCTAssertTrue(e.ownSupplyOffers.filter { $0.companyID == id }.isEmpty)
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        XCTAssertNil(product.listPrice)
        XCTAssertEqual(e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice), .done)
        XCTAssertEqual(e.ownSupplyOffers.filter { $0.companyID == id }.map { $0.lineID }, [product.id])
        e.removeDeskPrice(companyID: id, product: product.id)
        XCTAssertTrue(e.ownSupplyOffers.filter { $0.companyID == id }.isEmpty)
    }

    func testPriceOutsideTheBandIsRefused() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        if case .refused = e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice * 5) {} else { XCTFail("expected refusal") }
        if case .refused = e.setDeskPrice(companyID: id, product: "nonsense", price: 10) {} else { XCTFail("expected refusal") }
    }

    func testUnsoldStockPilesUpAndCostsStorage() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        for _ in 0..<14 { e.nextDay() }
        let summary = try XCTUnwrap(e.salesDesk(companyID: id))
        XCTAssertGreaterThan(summary.unsoldUnits, 0)
        XCTAssertGreaterThan(summary.storagePerWeek, 0)
    }

    func testAcceptedRequestIsAllocatedAndDelivered() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        for _ in 0..<14 { e.nextDay() }
        let rid = try XCTUnwrap(e.receiveDeskRequest(companyID: id, request: DeskIncoming(buyerKey: "shop", buyerName: "Shop", product: product.id, quantity: 1, price: product.referencePrice, deliveryWeeks: 1)))
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: rid), .done)
        XCTAssertEqual(SalesDesk.requests(e.state, companyID: id).first { $0.id == rid }?.allocated, 1)
        for _ in 0..<14 { e.nextDay() }
        XCTAssertEqual(SalesDesk.requests(e.state, companyID: id).first { $0.id == rid }?.status, .delivered)
    }

    func testSellerCannotDeliverStockItDoesNotHave() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        e.update { s, _, _ in
            _ = SalesDesk.receiveGoods(&s, companyID: id, DeskIncoming(id: "r1", buyerKey: "a", buyerName: "A", product: product.id, quantity: 500, price: product.referencePrice, deliveryWeeks: 1))
            _ = SalesDesk.accept(&s, companyID: id, requestID: "r1")
        }
        let request = try XCTUnwrap(SalesDesk.requests(e.state, companyID: id).first)
        XCTAssertEqual(request.allocated, 0)
        XCTAssertEqual(SalesDesk.stock(e.state, companyID: id, product: product.id), 0)
    }

    func testManagerMustBeAnEmployeeOfTheCompany() throws {
        var (e, id) = try factory()
        XCTAssertEqual(e.setDeskManager(companyID: id, personID: -123456), .refused("Hire this person into the company first."))
    }

    func testReceivedRequestPostsOneDecisionAndAnsweringAcceptsIt() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        let rid = try XCTUnwrap(e.receiveDeskRequest(companyID: id, request: DeskIncoming(buyerKey: "shop", buyerName: "Shop", product: product.id, quantity: 1, price: product.referencePrice * 0.6, deliveryWeeks: 1)))
        let message = try XCTUnwrap(e.state.inbox.first { $0.actionID == SalesDesk.action && $0.companyID == id })
        XCTAssertEqual(message.status, "open")
        XCTAssertEqual(message.options.count, 3)
        XCTAssertTrue(e.answerDecision(messageID: message.id, option: 1).applied)
        XCTAssertEqual(SalesDesk.requests(e.state, companyID: id).first { $0.id == rid }?.status, .countered)
    }

    func testDeskAnswerClosesTheDecisionMessage() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        let rid = try XCTUnwrap(e.receiveDeskRequest(companyID: id, request: DeskIncoming(buyerKey: "shop", buyerName: "Shop", product: product.id, quantity: 1, price: product.referencePrice, deliveryWeeks: 1)))
        XCTAssertEqual(e.declineDeskRequest(companyID: id, requestID: rid), .done)
        XCTAssertEqual(e.state.inbox.first { $0.actionID == SalesDesk.action && $0.companyID == id }?.status, "done")
    }

    func testOwnerCanOverrideTheManagersDecision() {
        var r = request("a", buyer: "x", qty: 5, price: 10)
        r.managedWeek = 3
        XCTAssertTrue(r.managerDecision(week: 4))
        XCTAssertFalse(r.managerDecision(week: 6))
    }

    func testARemoteRequestSendsItsAnswerAndDeliveryToTheServer() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        for _ in 0..<14 { e.nextDay() }
        let incoming = DeskIncoming(id: "srv-1", buyerKey: "u1:own.4", buyerName: "Far Shop", product: product.id, quantity: 1, price: product.referencePrice, deliveryWeeks: 1)
        XCTAssertEqual(e.receiveDeskRequest(companyID: id, request: incoming), "srv-1")
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: incoming), "the same server request is taken once")
        XCTAssertEqual(e.acceptDeskRequest(companyID: id, requestID: "srv-1"), .done)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept])
        for _ in 0..<14 { e.nextDay() }
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-1")?.status, .delivered)
        XCTAssertEqual(e.deskReplies.map { $0.reply }, [.accept, .deliver(1)])
        e.clearDeskReplies(e.deskReplies)
        XCTAssertTrue(e.deskReplies.isEmpty)
        var fx = 1.0
        e.update { s, _, c in fx = c.currency("UK", s).rate }
        let rev0 = e.state.company(id)?.books.total["rev"] ?? 0
        let sale = OnlineSettlement(id: "desk-1", amount: product.referencePrice / fx, currency: "GBP", kind: "desk_sale", label: "Sold to Far Shop",
                                    companyKey: "own.\(id)", meta: .object(["buyer": "Far Shop"]))
        XCTAssertEqual(e.bookOnlineSettlements([sale, sale]).count, 2)
        XCTAssertEqual((e.state.company(id)?.books.total["rev"] ?? 0) - rev0, product.referencePrice, accuracy: 1, "the server's payment is the sale, booked once")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testTheServerClosingARequestSendsNothingBack() throws {
        var (e, id) = try factory()
        let product = try XCTUnwrap(e.salesDesk(companyID: id)?.products.first)
        e.setDeskPrice(companyID: id, product: product.id, price: product.referencePrice)
        _ = e.receiveDeskRequest(companyID: id, request: DeskIncoming(id: "srv-3", buyerKey: "u2", buyerName: "Shop", product: product.id, quantity: 1, price: product.referencePrice))
        XCTAssertTrue(e.closeDeskRequest(companyID: id, requestID: "srv-3"))
        XCTAssertEqual(e.deskRequest(companyID: id, requestID: "srv-3")?.status, .declined)
        XCTAssertTrue(e.deskReplies.isEmpty)
    }

    func testACounterFromAnotherSellerReachesTheBuyerAsADecision() throws {
        var (e, id) = try factory()
        XCTAssertTrue(e.receiveDeskCounter(companyID: id, requestID: "srv-2", seller: "Mill Co", product: "Flour", quantity: 4, price: 120))
        XCTAssertFalse(e.receiveDeskCounter(companyID: id, requestID: "srv-2", seller: "Mill Co", product: "Flour", quantity: 4, price: 120))
        let m = try XCTUnwrap(e.state.inbox.first { $0.actionID == SalesDesk.counterAction && $0.companyID == id })
        XCTAssertTrue(e.answerDecision(messageID: m.id, option: 0).applied)
        XCTAssertEqual(e.deskReplies, [DeskReplyItem(requestID: "srv-2", reply: .take)])
    }

    func testAGoodsRequestNeedsAListedPrice() throws {
        var (e, id) = try factory()
        XCTAssertNil(e.receiveDeskRequest(companyID: id, request: DeskIncoming(id: "srv-4", kind: .goods, buyerKey: "u3", buyerName: "Shop", product: "none", quantity: 1, price: 10)))
        XCTAssertTrue(e.deskReplies.isEmpty)
    }
}
