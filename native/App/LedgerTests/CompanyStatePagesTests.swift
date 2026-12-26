import XCTest
import SwiftUI
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class CompanyStatePagesTests: XCTestCase {
    private func stopped(_ change: (inout Company) -> Void) throws -> (GameEngine, Company) {
        var e = try GameEngine.showcase(wealthy: false)
        let id = try XCTUnwrap(e.state.liveCompanies.first?.id)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            change(&s.companies[i])
        }
        return (e, try XCTUnwrap(e.state.company(id)))
    }

    private func opens(_ state: (GameEngine, Company), _ name: String) {
        let page = CompanyStoppedToday(engine: state.0, company: state.1, others: 0, openManage: {})
            .environment(GameStore())
            .frame(width: 361)
        XCTAssertNotNil(ImageRenderer(content: page).uiImage, name)
    }

    func testEveryStoppedCompanyPageOpens() throws {
        let closed = try stopped { $0.status = .closed; $0.noteClosedByOwner() }
        opens(closed, "closed")
        XCTAssertEqual(CompanyStatePill.pill(closed.1)?.text, "Closed")
        let shut = try stopped { $0.status = .bust }
        opens(shut, "shut down")
        XCTAssertEqual(CompanyStatePill.pill(shut.1)?.text, "Shut down")
        let sold = try stopped { $0.status = .sold }
        opens(sold, "sold")
        XCTAssertEqual(CompanyStatePill.pill(sold.1)?.text, "Sold")
    }
}
