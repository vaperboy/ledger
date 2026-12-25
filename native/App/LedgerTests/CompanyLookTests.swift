import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class CompanyLookTests: XCTestCase {
    private func freshCafe() throws -> (GameEngine, Company) {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
        return (e, try XCTUnwrap(e.state.companies.first))
    }

    func testSavingALookWritesOnlyWhatChanged() throws {
        var (e, co) = try freshCafe()
        let now: BusinessLook = BusinessLook.of(e, co)
        XCTAssertEqual(now.sign, .board)
        XCTAssertEqual(now.lettering, .clean)
        var next: BusinessLook = now
        next.hue = "fin"
        next.sign = .neon
        next.lettering = .classic
        next.save(over: now, companyID: co.id, perks: [], to: &e)
        let saved: BusinessLook = BusinessLook.of(e, try XCTUnwrap(e.state.company(co.id)))
        XCTAssertEqual(saved, next)
    }

    func testEveryLookPartKeepsItsIdentifierAndPageTitle() {
        XCTAssertEqual(BusinessTab.allCases.map(\.identifier), ["company-look-colour", "company-look-icon", "company-look-banner", "company-look-name"])
        XCTAssertEqual(BusinessTab.allCases.map(\.pageTitle), ["Colour", "Logo", "Banner", "Name and sign"])
    }

    func testTheSharedLookCarriesTheSign() throws {
        var (e, co) = try freshCafe()
        _ = e.setCompanySign(companyID: co.id, style: .painted, lettering: .hand)
        let shared: [CompanyLookShare] = OnlineSession.companyLooks(e)
        for l in shared where l.id == "own.\(co.id)" {
            XCTAssertEqual(l.signStyle, .painted)
            XCTAssertEqual(l.signLettering, .hand)
        }
        let old = Data(#"{"id":"own.1","logo":"","hue":"","mark":"","trade":"cafe"}"#.utf8)
        let decoded: CompanyLookShare = try JSONDecoder().decode(CompanyLookShare.self, from: old)
        XCTAssertEqual(decoded.signStyle, .board)
        XCTAssertEqual(decoded.signLettering, .clean)
    }

    func testRankingsRowFallsBackWithoutAStanding() {
        XCTAssertEqual(CompanyShowPlace.rankings.detail(nil), "Against other players")
        XCTAssertEqual(CompanyShowPlace.rankings.detail(CompanyTradeStanding(rank: 4, total: 9, trade: "Cafe", city: "Bristol")), "4th cafe in Bristol")
    }

    func testWhereItShowsListsFivePlacesInOrder() {
        XCTAssertEqual(CompanyShowPlace.allCases.map(\.link), ["Map", "Profile", "Rankings", "Market", "Group"])
    }
}
