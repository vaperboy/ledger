import XCTest
import GameCore

final class HoldingsTests: XCTestCase {
    private let me = OwnerRef.player("You")
    private let rival = OwnerRef.player("Rival")
    private let building = AssetRef(kind: .building, id: 1)
    private let truck = AssetRef(kind: .vehicle, id: 2)
    private let oven = AssetRef(kind: .equipment, id: 3)

    private func sample() throws -> Holdings {
        var h = Holdings()
        try h.add(HoldingRecord(ref: building, owner: me, usedBy: 10, detail: ["value": .number(500)]))
        try h.add(HoldingRecord(ref: truck, owner: me))
        try h.add(HoldingRecord(ref: oven, owner: rival, usedBy: 10))
        return h
    }

    func testAddRejectsDuplicate() throws {
        var h = try sample()
        XCTAssertThrowsError(try h.add(HoldingRecord(ref: truck, owner: rival))) { XCTAssertEqual($0 as? HoldingsError, .alreadyHeld(self.truck)) }
        XCTAssertEqual(h.records.count, 3)
    }

    func testSameIdDifferentKindIsAllowed() throws {
        var h = try sample()
        try h.add(HoldingRecord(ref: AssetRef(kind: .plot, id: 1), owner: me))
        XCTAssertEqual(h.records.count, 4)
    }

    func testRemove() throws {
        var h = try sample()
        let gone = try h.remove(truck)
        XCTAssertEqual(gone.owner, me)
        XCTAssertFalse(h.contains(truck))
        XCTAssertThrowsError(try h.remove(truck)) { XCTAssertEqual($0 as? HoldingsError, .unknownAsset(self.truck)) }
    }

    func testTransferChangesOwnerAndFreesIt() throws {
        var h = try sample()
        try h.transfer(building, to: rival)
        XCTAssertEqual(h.record(building)?.owner, rival)
        XCTAssertNil(h.record(building)?.usedBy)
        XCTAssertThrowsError(try h.transfer(AssetRef(kind: .plot, id: 9), to: me))
    }

    func testAssignAndUnassign() throws {
        var h = try sample()
        try h.assign(truck, toBusiness: 11)
        XCTAssertEqual(h.record(truck)?.usedBy, 11)
        try h.assign(truck, toBusiness: 12)
        XCTAssertEqual(h.record(truck)?.usedBy, 12)
        try h.unassign(truck)
        XCTAssertNil(h.record(truck)?.usedBy)
        XCTAssertThrowsError(try h.assign(AssetRef(kind: .plot, id: 9), toBusiness: 1))
        XCTAssertThrowsError(try h.unassign(AssetRef(kind: .plot, id: 9)))
    }

    func testSetDetail() throws {
        var h = try sample()
        try h.setDetail(truck, ["value": .number(7)])
        XCTAssertEqual(h.record(truck)?.detail["value"], .number(7))
        XCTAssertThrowsError(try h.setDetail(AssetRef(kind: .plot, id: 9), [:]))
    }

    func testUsedByBusiness() throws {
        let h = try sample()
        XCTAssertEqual(Set(h.used(by: 10).map(\.ref)), [building, oven])
        XCTAssertEqual(h.used(by: 10, kind: .equipment).map(\.ref), [oven])
        XCTAssertTrue(h.used(by: 99).isEmpty)
    }

    func testIdle() throws {
        let h = try sample()
        XCTAssertEqual(h.idle(of: me).map(\.ref), [truck])
        XCTAssertTrue(h.idle(of: rival).isEmpty)
        XCTAssertEqual(h.idle(of: me, kind: .vehicle).map(\.ref), [truck])
        XCTAssertTrue(h.idle(of: me, kind: .building).isEmpty)
    }

    func testHeldByOwner() throws {
        let h = try sample()
        XCTAssertEqual(Set(h.held(by: me).map(\.ref)), [building, truck])
        XCTAssertEqual(h.held(by: me, kind: .building).map(\.ref), [building])
        XCTAssertTrue(h.held(by: .venture(4)).isEmpty)
    }

    func testNetWorthIsAssetsPlusCashMinusDebts() throws {
        let h = try sample()
        let values: [AssetRef: Double] = [building: 500, truck: 40, oven: 25]
        let worth = h.netWorth(of: me, cash: 100, debts: 60) { values[$0.ref] ?? 0 }
        XCTAssertEqual(worth, 580, accuracy: 0.001)
        XCTAssertEqual(h.assetValue(of: rival) { values[$0.ref] ?? 0 }, 25, accuracy: 0.001)
    }

    func testNetWorthCanBeNegative() {
        XCTAssertEqual(Holdings().netWorth(of: me, cash: 10, debts: 50) { _ in 1 }, -40, accuracy: 0.001)
    }
}
