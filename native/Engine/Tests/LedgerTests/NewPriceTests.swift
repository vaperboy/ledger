import XCTest
import GameCore
import Businesses
import Finance
@testable import Businesses
import Production
import PlayerMarket
@testable import Simulation

final class NewPriceTests: XCTestCase {
    private func board(_ e: GameEngine, _ model: String, times: Double) -> ItemMarketBoard {
        let base = 1000.0
        return ItemMarketBoard(country: e.state.homeCountryCode, items: [ItemMarketQuote(key: ItemMarket.modelKey(model), price: base * times, base: base, buy: base * times, sell: base * times * 0.97, estimated: false)])
    }

    func testANewProductionMachineCostsTheSharedPriceWithinItsLimits() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try e.startProductionLine(building: setup.farm, recipeID: "extract-grain").get()
        let catalogue = try XCTUnwrap(BuildTestSupport.rules(e).production.machineSpec(.harvester)).purchasePrice
        var paid: [Double] = []
        for (times, expected) in [(1.2, 1.2), (4, 1.5), (0.1, 0.7)] {
            e.applyItemPrices(board(e, "mach.harvester", times: times))
            let cash = e.state.cash
            _ = try e.buyProductionMachine(line: line, kind: .harvester).get()
            XCTAssertEqual(cash - e.state.cash, catalogue * expected, accuracy: 1, "at \(times)")
            paid.append(catalogue * expected)
        }
        let records = e.state.machineRecords(inLine: line)
        XCTAssertEqual(records.compactMap { $0.detail[ProductionMachineDetail.paid]?.double }.reduce(0, +), paid.reduce(0, +), accuracy: 1)
        BuildTestSupport.week(&e)
        for record in e.state.machineRecords(inLine: line) {
            let detail = record.detail
            let condition = try XCTUnwrap(detail[ProductionMachineDetail.condition]?.double)
            XCTAssertEqual(try XCTUnwrap(detail[ProductionMachineDetail.value]?.double), try XCTUnwrap(detail[ProductionMachineDetail.paid]?.double) * condition, accuracy: 1)
        }
    }

    func testEquipmentAndVehiclesFollowTheSharedPriceWhenShownAndWhenBought() throws {
        for trade in ["cafe", "taxi"] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
            e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
            guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("no \(trade)") }
            let wantsVehicle = trade == "taxi"
            let item = try XCTUnwrap(e.equipmentNeeds(companyID: id).first { $0.isVehicle == wantsVehicle && !$0.isSoftware && $0.kind != "svc" })
            let spec = try XCTUnwrap(e.data.catalog[trade]?.allEquipment.first { $0.id == item.equipmentID })
            let model = spec.vehicleModels?.first.map { ModelKey.vehicle(modelID: $0) } ?? ModelKey.equipment(trade: trade, equipmentID: spec.id)
            let catalogue = e.equipmentPrice(companyID: id, equipmentID: item.equipmentID)
            XCTAssertGreaterThan(catalogue, 0)
            for (times, expected) in [(4, 1.5), (0.1, 0.7), (1.3, 1.3)] {
                e.applyItemPrices(board(e, model, times: times))
                XCTAssertEqual(e.equipmentPrice(companyID: id, equipmentID: item.equipmentID), catalogue * expected, accuracy: 1, "\(trade) at \(times)")
                let cash = e.state.cash
                XCTAssertEqual(e.buyEquipmentItem(companyID: id, equipmentID: item.equipmentID), .ok, "\(trade) at \(times)")
                if !wantsVehicle { XCTAssertEqual(cash - e.state.cash, catalogue * expected, accuracy: 1, "\(trade) at \(times)") }
                XCTAssertEqual(try XCTUnwrap(e.averagePrice(model: model)).estimated, false)
            }
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }
}
