import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class GroupOwnershipPagesTests: XCTestCase {
    private func place(_ links: [OwnershipLayout.Link], width: CGFloat = 320) -> OwnershipLayout.Placed {
        OwnershipLayout.place(links, width: width, cellMin: 96, cellMax: 128, nodeHeight: 120, gap: 52)
    }

    private func direct(_ count: Int) -> [OwnershipLayout.Link] {
        (0..<count).map { (i: Int) -> OwnershipLayout.Link in OwnershipLayout.Link(id: "co:\(i)", parentID: "you") }
    }

    private func assertNoOverlap(_ p: OwnershipLayout.Placed, file: StaticString = #filePath, line: UInt = #line) {
        let all: [CGPoint] = Array(p.points.values)
        for i in all.indices {
            XCTAssertGreaterThanOrEqual(all[i].x - p.cell / 2, -0.001, file: file, line: line)
            XCTAssertLessThanOrEqual(all[i].x + p.cell / 2, p.size.width + 0.001, file: file, line: line)
            for j in all.indices where j > i && all[i].y == all[j].y {
                XCTAssertGreaterThanOrEqual(abs(all[i].x - all[j].x), p.cell - 0.001, file: file, line: line)
            }
        }
    }

    func testOneCompanySitsUnderYouInTheMiddle() {
        let p = place(direct(1))
        XCTAssertEqual(p.size.width, 320)
        XCTAssertEqual(p.points["you"], CGPoint(x: 160, y: 0))
        XCTAssertEqual(p.points["co:0"], CGPoint(x: 160, y: 172))
        assertNoOverlap(p)
    }

    func testFiveCompaniesKeepTheirRoomAndScroll() {
        let p = place(direct(5))
        XCTAssertEqual(p.cell, 96)
        XCTAssertEqual(p.size.width, 480)
        XCTAssertEqual(p.points["you"]?.x, 240)
        XCTAssertEqual(p.points.count, 6)
        assertNoOverlap(p)
    }

    func testThirtyCompaniesNeverOverlapAndCanZoomOut() {
        let p = place(direct(30))
        XCTAssertEqual(p.size.width, 2880)
        XCTAssertEqual(p.points.count, 31)
        assertNoOverlap(p)
        XCTAssertEqual(OwnershipLayout.fit(content: p.size.width, width: 320), 0.4)
        XCTAssertEqual(OwnershipLayout.fit(content: 300, width: 320), 1)
    }

    func testACompanyOwnedThroughAnotherSitsBelowIt() {
        let p = place([OwnershipLayout.Link(id: "venture:1", parentID: "you"), OwnershipLayout.Link(id: "co:1", parentID: "venture:1"),
                       OwnershipLayout.Link(id: "co:2", parentID: "you")])
        XCTAssertEqual(p.points["co:1"]?.x, p.points["venture:1"]?.x)
        XCTAssertEqual(p.points["co:1"]?.y, 344)
        XCTAssertEqual(p.size.height, 464)
        assertNoOverlap(p)
    }

    func testAllCompaniesShowsEveryCompanyAndSortsThreeWays() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let list: [GroupEntity] = GroupEntities.build(e)
        let sum = GroupCompaniesSummary.make(e, list: list)
        XCTAssertEqual(Set(sum.lines.map(\.id)), Set(list.map(\.id)))
        let values: [Double] = sum.sorted(.value).map(\.entity.value)
        XCTAssertEqual(values, values.sorted(by: >))
        let profits: [Double] = sum.sorted(.profit).map(\.entity.profit)
        XCTAssertEqual(profits, profits.sorted(by: >))
        let ranks: [Int] = sum.sorted(.needs).map(\.needsRank)
        XCTAssertEqual(ranks, ranks.sorted())
    }

    func testACompanyWithNoHistorySaysNew() {
        XCTAssertEqual(GroupCompaniesSummary.changeText(hasChange: false, share: nil), "New")
        XCTAssertEqual(GroupCompaniesSummary.changeText(hasChange: true, share: nil), "New")
        XCTAssertEqual(GroupCompaniesSummary.changeText(hasChange: true, share: 0.031), "+3.1%")
    }

    func testWhoOwnsWhatDrawsEveryCompany() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let list: [GroupEntity] = GroupEntities.build(e)
        let sum = StructureSummary.make(e, list: list)
        XCTAssertEqual(Set(sum.nodes.compactMap(\.entityID)), Set(list.map(\.id)))
        let p = place(sum.links)
        XCTAssertEqual(p.points.count, sum.nodes.count + 1)
        assertNoOverlap(p)
    }
}
