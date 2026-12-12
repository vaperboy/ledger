import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class DeliveryServiceTests: XCTestCase {
    private func deliveryOn(_ e: inout GameEngine, _ id: Int, on: Bool = true) {
        e.update { s, d, _ in XCTAssertEqual(SalesWays.setOn(&s, companyID: id, kind: "platform", on: on, data: d), .changed) }
    }

    private func openUp(_ e: inout GameEngine, _ ids: [Int]) {
        e.update { s, d, _ in
            for id in ids { guard let co = s.company(id), let bd = d.catalog[co.type] else { continue }
                for doc in Documents.needed(co, bd, World(state: s, data: d)) { _ = Documents.apply(doc, companyID: id, state: &s, data: d) } }
        }
        for _ in 0..<40 where ids.contains(where: { e.state.company($0)?.status != .open }) { ScenarioTests.play(&e, days: 7) }
        for id in ids { XCTAssertEqual(e.state.company(id)?.status, .open, "company \(id) did not open: \(OpeningChecklist.items(e.state.company(id)!, e.data.catalog[e.state.company(id)!.type]!, World(state: e.state, data: e.data)).filter { !$0.isDone }.map { $0.title + $0.detail })") }
    }

}
