import XCTest
import GameCore
import Countries
import Finance
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class MoneyLoopEquipmentTests: XCTestCase {
    private func days(_ e: inout GameEngine, _ n: Int) { for _ in 0..<n { e.nextDay() } }

    func testEveryEquipmentItemBoughtNewAndListedAgainEarnsNoMore() throws {
        let (base, id) = try MoneyLoop.withShop()
        var control = base
        days(&control, 38)
        let needs = base.equipmentNeeds(companyID: id).filter { !$0.isSoftware }.prefix(12)
        XCTAssertFalse(needs.isEmpty)
        var sold = 0
        for need in needs {
            var e = base
            let before = Set(e.state.machines(ofBusiness: id, line: need.equipmentID).map(\.ref)).union(e.state.vehicles(of: id).map { AssetRef(kind: .vehicle, id: $0["id"].int) })
            let worth0 = e.netWorth.total
            let cash0 = e.state.cash
            guard e.buyEquipmentItem(companyID: id, equipmentID: need.equipmentID, quantity: 1) == .ok else { continue }
            let paid = cash0 - e.state.cash
            XCTAssertLessThanOrEqual(e.netWorth.total, worth0 + MoneyLoop.tolerance, "\(need.equipmentID): paid \(MoneyLoop.money(paid)), net worth rose \(MoneyLoop.money(e.netWorth.total - worth0)) on the spot")
            days(&e, 2)
            let machines = e.state.machines(ofBusiness: id, line: need.equipmentID).filter { !before.contains($0.ref) }
            let vehicles = e.state.vehicles(of: id).filter { !before.contains(AssetRef(kind: .vehicle, id: $0["id"].int)) }
            var listed = false
            for m in machines { if let u = m.detail[MachineDetail.unit]?.int, !e.sellEquipmentUnit(companyID: id, equipmentID: need.equipmentID, unitID: u).isRefused { listed = true } }
            for v in vehicles { if !e.sellVehicle(companyID: id, vehicleID: v["id"].int).isRefused { listed = true } }
            guard listed else { continue }
            let asked = e.myMarketListings().reduce(0) { $0 + $1.totalPrice }
            let net = asked - SaleFee.onSale(of: asked)
            XCTAssertLessThanOrEqual(net, paid + MoneyLoop.tolerance, "\(need.equipmentID): paid \(MoneyLoop.money(paid)) new, the system lists it two days later at \(MoneyLoop.money(asked)), \(MoneyLoop.money(net)) after the sale fee")
            days(&e, 36)
            let got = e.state.cash - control.state.cash + paid
            sold += 1
            XCTAssertLessThanOrEqual(got, paid + MoneyLoop.tolerance, "\(need.equipmentID): paid \(MoneyLoop.money(paid)), cash difference to a control run is \(MoneyLoop.money(got)) after listing and waiting")
        }
        XCTAssertGreaterThan(sold, 0, "nothing could be bought and listed, probe did not run")
    }

    func testEquipmentQuantityExtremesNeverPayTheBuyer() throws {
        let (base, id) = try MoneyLoop.withShop()
        let need = try XCTUnwrap(base.equipmentNeeds(companyID: id).first { !$0.isSoftware })
        for q in [-5, -1, 0, Int.min, Int.max] {
            var e = base
            let a = MoneyLoop.book(e)
            _ = e.buyEquipmentItem(companyID: id, equipmentID: need.equipmentID, quantity: q)
            MoneyLoop.noGain("equipment quantity \(q)", from: a, to: MoneyLoop.book(e))
        }
    }

    func testEndingAnEquipmentLeaseTwiceOrWithoutOneChangesNoMoney() throws {
        let (base, id) = try MoneyLoop.withShop()
        var e = base
        let a = MoneyLoop.book(e)
        for need in e.equipmentNeeds(companyID: id) { _ = e.endEquipmentLease(companyID: id, equipmentID: need.equipmentID); _ = e.endEquipmentLease(companyID: id, equipmentID: need.equipmentID) }
        MoneyLoop.noGain("ending leases that do not exist", from: a, to: MoneyLoop.book(e))
    }

    func testSellingTheSameMachineTwiceListsItOnce() throws {
        let (base, id) = try MoneyLoop.withShop()
        var e = base
        let need = try XCTUnwrap(e.equipmentNeeds(companyID: id).first { !$0.isSoftware && !$0.isVehicle && $0.have >= 1 })
        let unit = try XCTUnwrap(e.state.machines(ofBusiness: id, line: need.equipmentID).first?.detail[MachineDetail.unit]?.int)
        XCTAssertFalse(e.sellEquipmentUnit(companyID: id, equipmentID: need.equipmentID, unitID: unit).isRefused)
        XCTAssertTrue(e.sellEquipmentUnit(companyID: id, equipmentID: need.equipmentID, unitID: unit).isRefused)
        XCTAssertEqual(e.myMarketListings().count, 1)
    }

    func testEveryLuxuryItemBoughtAndSoldTheSameWeekLosesMoney() throws {
        let base = try MoneyLoop.rich(cash: 50_000_000_000)
        var checked = 0
        for item in Luxury.categories.flatMap(\.items) {
            var e = base
            let a = MoneyLoop.book(e)
            guard e.buyLuxury(itemID: item.id) == .ok, let piece = e.luxuryPieces.last else { continue }
            MoneyLoop.noGain("\(item.id) right after buying", from: a, to: MoneyLoop.book(e))
            _ = e.sellLuxury(pieceID: piece.id)
            checked += 1
            MoneyLoop.noGain("\(item.id) bought and sold", from: a, to: MoneyLoop.book(e))
        }
        XCTAssertGreaterThan(checked, 10)
    }

    func testLuxuryBoughtOnFinanceThenSoldAndRepaidLosesMoney() throws {
        let base = try MoneyLoop.rich(cash: 50_000_000_000)
        var checked = 0
        for item in Luxury.categories.flatMap(\.items).prefix(40) {
            var e = base
            let a = MoneyLoop.book(e)
            guard e.buyLuxuryFinanced(itemID: item.id) == .ok, let piece = e.luxuryPieces.last else { continue }
            _ = e.sellLuxury(pieceID: piece.id)
            for loan in e.state.loans where loan.kind != "start" { _ = e.repayLoan(id: loan.id, amount: loan.balance) }
            checked += 1
            MoneyLoop.noGain("\(item.id) financed, sold, loan repaid", from: a, to: MoneyLoop.book(e))
        }
        XCTAssertGreaterThan(checked, 0, "no luxury item could be financed")
    }

    func testLuxuryThroughACompanyThenSoldLosesMoney() throws {
        let (base, id) = try MoneyLoop.withShop(trade: "cafe")
        var checked = 0
        for item in Luxury.categories.flatMap(\.items) where !base.luxuryCompanies(itemID: item.id).isEmpty {
            var e = base
            let a = MoneyLoop.book(e)
            guard e.buyLuxury(itemID: item.id, throughCompany: id) == .ok, let piece = e.luxuryPieces.last else { continue }
            _ = e.sellLuxury(pieceID: piece.id)
            checked += 1
            MoneyLoop.noGain("\(item.id) bought through the company and sold", from: a, to: MoneyLoop.book(e))
        }
        _ = checked
    }

    func testLuxurySoldTwiceInTheSameWeekPaysOnce() throws {
        var e = try MoneyLoop.rich(cash: 50_000_000_000)
        let item = try XCTUnwrap(Luxury.categories.flatMap(\.items).first { $0.price > 1000 })
        XCTAssertEqual(e.buyLuxury(itemID: item.id), .ok)
        let piece = try XCTUnwrap(e.luxuryPieces.last)
        _ = e.sellLuxury(pieceID: piece.id)
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.sellLuxury(pieceID: piece.id), 0)
        MoneyLoop.noGain("selling the same luxury piece again", from: a, to: MoneyLoop.book(e))
    }
}
