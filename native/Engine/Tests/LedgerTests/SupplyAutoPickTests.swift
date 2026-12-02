import XCTest
import GameCore
import Finance
import Simulation
@testable import Businesses

final class SupplyAutoPickTests: XCTestCase {
    private func opened(_ trade: String, seed: Int = 3) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: seed, story: .fresh, tradeID: trade, chooseFirstItem: true)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        if let choice = e.firstItemChoices(companyID: id).first {
            XCTAssertFalse(e.chooseFirstItem(companyID: id, itemID: choice.id).isRefused, trade)
        }
        return (e, id)
    }

    func testEveryStarterTradeOpensWithStockAndUpkeepSupplied() throws {
        for trade in TradeUnlocks.starterIDs {
            let (e, id) = try opened(trade)
            for group in e.supplyLines(companyID: id) where SupplyAutoPick.isAutomatic(group: group.name) {
                for row in group.rows where row.governed == nil && !row.offers.isEmpty {
                    XCTAssertNotNil(row.now, "\(trade): \(row.id) has no supplier")
                }
            }
        }
    }

    func testAnOwnCompanySuppliesTheNewCompanyFirst() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4243)
        var bakery = 0
        var cafe = 0
        e.update { s, data, ctx in
            Ledger.move(&s, .me, 160_000_000, why: "Test funds")
            guard case .success(let b) = CompanySetup.create(&s, tradeID: "bakery", cityID: s.player.cityID, data: data, context: ctx), let bi = s.companyIndex(b) else { return }
            s.companies[bi].status = .open
            bakery = b
            guard case .success(let c) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) else { return }
            cafe = c
        }
        XCTAssertGreaterThan(bakery, 0)
        XCTAssertGreaterThan(cafe, 0)
        let link = try XCTUnwrap(IntercompanySupply.link(e.state, buyer: cafe, kind: "bread"), "the own bakery should supply the new cafe's bread")
        XCTAssertEqual(link.supplierID, bakery)
        XCTAssertEqual(link.mode, "mkt")
        XCTAssertNil(IntercompanySupply.link(e.state, buyer: cafe, kind: "clean"), "services stay the player's choice")
    }

    func testThePlayerCanStillChangeAnAutomaticPick() throws {
        let (e0, id) = try opened("cafe")
        var e = e0
        guard let row = e.supplyLines(companyID: id).flatMap({ $0.rows }).first(where: { SupplyAutoPick.isAutomatic(group: $0.group) && $0.canSwitch && $0.governed == nil }),
              let other = row.offers.first(where: { !$0.isCurrent && $0.blocked == nil }) else { throw XCTSkip("no other supplier on offer") }
        XCTAssertEqual(e.chooseSupply(companyID: id, change: other.change), .ok)
        let after = try XCTUnwrap(e.supplyLines(companyID: id).flatMap { $0.rows }.first { $0.id == row.id })
        XCTAssertEqual(after.now?.id, other.id)
    }
}
