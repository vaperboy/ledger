import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class CompanyMenuReadsTests: XCTestCase {
    private func source() -> CustomersCompetitionTests {
        #if canImport(ObjectiveC)
        return CustomersCompetitionTests()
        #else
        return CustomersCompetitionTests(name: "reads", testClosure: { _ in })
        #endif
    }

    private func cafe() throws -> (GameEngine, Int) {
        try source().engineWithCafe(weeks: 2)
    }

    func testAPreviewGivesEngineFiguresAndAddsNothing() throws {
        let (e, id) = try cafe()
        let before: [SalesItem] = e.salesItems(companyID: id)
        var tried = 0
        for o in e.newItemOptions(companyID: id, isService: false).options {
            let p = try XCTUnwrap(e.newItemPreview(companyID: id, name: o.name, isService: false, retailID: nil))
            guard p.refusal == nil else { continue }
            tried += 1
            XCTAssertGreaterThan(p.marketPrice, 0, o.name)
            XCTAssertGreaterThan(p.unitCost, 0, o.name)
            XCTAssertEqual(p.prices.count, 12)
            XCTAssertEqual(p.weeklyUnits.count, 12)
            XCTAssertGreaterThanOrEqual(p.weeklyUnits.first ?? 0, p.weeklyUnits.last ?? 0, o.name)
        }
        XCTAssertGreaterThan(tried, 0)
        XCTAssertEqual(e.salesItems(companyID: id), before)
    }

    func testAPreviewSaysWhyItCannotBeAdded() throws {
        let (e, id) = try cafe()
        let name: String = try XCTUnwrap(e.salesItems(companyID: id).first?.name)
        XCTAssertNotNil(e.newItemPreview(companyID: id, name: name, isService: false, retailID: nil)?.refusal)
    }

    func testANewItemNamesItsMainMaterialAndWhoSellsIt() throws {
        let (e, id) = try cafe()
        var seen = 0
        for o in e.newItemOptions(companyID: id, isService: false).options {
            let p = try XCTUnwrap(e.newItemPreview(companyID: id, name: o.name, isService: false, retailID: nil))
            guard p.refusal == nil else { continue }
            seen += 1
            let material = try XCTUnwrap(p.material, o.name)
            let row = e.supplierGoods(companyID: id).first { $0.name == material }
            let seller: String? = row?.contracts.first.map { $0.isOwn ? "Your own production" : $0.sellerName }
            if row != nil { XCTAssertEqual(p.supplier, seller, o.name) }
        }
        XCTAssertGreaterThan(seen, 0)
    }

    func testAnOfferedContractIsARequestAndSigningItEndsIt() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            s.addMessage(from: "Green Fork", title: "Lunches", body: "", companyID: id, status: "open",
                         options: [.object(["l": "Sign"]), .object(["l": "Say no"])], action: VolumeContracts.action,
                         data: .object(["name": "Lunches", "who": "Green Fork", "u": 60, "d": 0.08, "wk": 26, "pay": 2, "cr": 0.8]))
        }
        let request = try XCTUnwrap(e.businessRequests(companyID: id).first)
        XCTAssertEqual(request.customer, "Green Fork")
        XCTAssertEqual(request.discountPercent, 8, accuracy: 0.001)
        XCTAssertEqual(request.weeks, 26)
        XCTAssertEqual(request.declineLabel, "Say no")
        XCTAssertGreaterThan(request.monthly ?? 0, 0)
        XCTAssertTrue(e.answer(messageID: request.id, option: 0))
        XCTAssertTrue(e.businessRequests(companyID: id).isEmpty)
        XCTAssertEqual(e.volumeContracts(companyID: id).count, 1)
    }

    func testAnAccountsMonthlyValueComesFromItsLastOrders() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("accts", .array([.object(["id": 1, "name": "Acme", "lastU": 10, "lastPm": 0.9])]))
        }
        XCTAssertGreaterThan(e.accountMonthly(companyID: id, accountID: 1) ?? 0, 0)
        XCTAssertNil(e.accountMonthly(companyID: id, accountID: 2))
    }

    private func shop() throws -> (GameEngine, Int) {
        try source().engine(trade: "hardware", weeks: 8)
    }

    private func requests(_ e: GameEngine, weeks: Int) -> [String] {
        var e = e
        var seen: [String] = []
        let id: Int = e.state.liveCompanies.first?.id ?? 0
        for _ in 0..<weeks {
            e.update { s, data, _ in
                s.week += 1
                guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
                BusinessRequests.weekly(&s, i, bd, data: data)
                for k in s.messages.indices where s.messages[k].status == "open" && s.messages[k].actionID == VolumeContracts.action {
                    seen.append("\(s.week) \(s.messages[k].title)")
                    s.messages[k].status = "done"
                }
            }
        }
        return seen
    }

    func testBusinessCustomersAskNowAndThenFromTheSeed() throws {
        let (e, _) = try shop()
        let first: [String] = requests(e, weeks: 104)
        XCTAssertGreaterThan(first.count, 1)
        XCTAssertLessThanOrEqual(first.count, 13)
        XCTAssertEqual(requests(e, weeks: 104), first)
    }

    private func ask(_ e: inout GameEngine, _ id: Int, once: Bool = false) throws -> BusinessRequest {
        e.update { s, _, _ in
            var d: [String: JSONValue] = ["name": "Standing order", "who": "Acme", "u": 4, "d": 0.05, "wk": 13, "pay": 2, "cr": 0.8, "breq": true]
            if once { d["once"] = true; d["when"] = .number(Double(s.week + 3)) }
            BusinessRequests.post(&s, companyID: id, data: .object(d), title: "Acme asks", talk: true)
        }
        return try XCTUnwrap(e.businessRequests(companyID: id).first)
    }

    func testSigningARequestGoesThroughTheContractPath() throws {
        var (e, id) = try shop()
        let standing: BusinessRequest = try ask(&e, id)
        XCTAssertEqual(standing.talkOption, 1)
        XCTAssertEqual(standing.declineOption, 2)
        let before: Int = e.volumeContracts(companyID: id).count
        XCTAssertTrue(e.answer(messageID: standing.id, option: 0))
        XCTAssertEqual(e.volumeContracts(companyID: id).count, before + 1)
        let event: BusinessRequest = try ask(&e, id, once: true)
        XCTAssertTrue(e.answer(messageID: event.id, option: 0))
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertTrue(VolumeContracts.bookedOrders(co, week: e.state.week).contains { $0.customer == "Acme" })
    }

    func testDecliningCostsALittleGoodwill() throws {
        var (e, id) = try shop()
        let r: BusinessRequest = try ask(&e, id)
        let before: Double = try XCTUnwrap(e.state.company(id)).reputation
        XCTAssertTrue(e.answer(messageID: r.id, option: 2))
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).reputation, max(0, before - BusinessRequests.declineGoodwill), accuracy: 0.001)
    }

    func testTalkingPriceGivesOneCounterOfferOrTheyWalk() throws {
        var (e, id) = try shop()
        let r: BusinessRequest = try ask(&e, id)
        XCTAssertTrue(e.answer(messageID: r.id, option: 1))
        if let next = e.businessRequests(companyID: id).first {
            XCTAssertNil(next.talkOption)
            XCTAssertLessThan(next.discountPercent, 5)
        } else {
            XCTAssertTrue(e.volumeContracts(companyID: id).isEmpty)
        }
    }

    func testLostCustomersHaveNamedCauses() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].reputation = 5
        }
        let causes: [LostCause] = e.lostCauses(companyID: id)
        XCTAssertTrue(causes.contains { $0.kind == .reviews })
        XCTAssertTrue(causes.allSatisfy { $0.count > 0 })
        XCTAssertEqual(Set(causes.map(\.kind)).count, causes.count)
    }

    private func priced(_ factor: Double) throws -> (GameEngine, Int) {
        var (e, id) = try cafe()
        for it in e.salesItems(companyID: id) { _ = e.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * factor) }
        for _ in 0..<14 { e.nextDay() }
        return (e, id)
    }

    func testAFairPriceIsNeverCalledTheReasonPeopleLeave() throws {
        let (e, id) = try priced(1)
        XCTAssertEqual(e.priceJudgement(companyID: id), .fair)
        XCTAssertFalse(e.lostCauses(companyID: id).contains { $0.kind == .price })
    }

    func testAPremiumPriceIsCalledTheReasonPeopleLeave() throws {
        let (e, id) = try priced(1.4)
        XCTAssertEqual(e.priceJudgement(companyID: id), .premium)
        XCTAssertTrue(e.lostCauses(companyID: id).contains { $0.kind == .price })
    }
}
