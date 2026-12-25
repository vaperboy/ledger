import XCTest
import GameCore
import Countries
import Property
import Simulation

final class CityOpenTownsTests: XCTestCase {
    private func facts(home: String = "oslo", business: String? = nil) -> [CityTownFact] {
        [("oslo", "Oslo"), ("bergen", "Bergen"), ("trondheim", "Trondheim")].map { id, name in
            CityTownFact(id: id, countryCode: "NO", name: name, home: id == home, capital: id == "oslo", starts: id == "oslo",
                         businesses: id == business ? 1 : 0)
        }
    }

    private func answer(open: Set<String>, next: (String, Double)? = nil) throws -> [String: CityCountryRead] {
        let towns = ["oslo", "bergen", "trondheim"].map { "{\"city\":\"\($0)\",\"open\":\(open.contains($0))}" }.joined(separator: ",")
        let coming = next.map { "{\"city\":\"\($0.0)\",\"opensAt\":\($0.1)}" } ?? "null"
        let json = "{\"country\":\"NO\",\"next\":\(coming),\"cities\":[\(towns)]}"
        return ["NO": try JSONDecoder().decode(CityCountryRead.self, from: Data(json.utf8))]
    }

    private let date: (Double) -> String = { "day \(Int($0))" }

    func testOfflineOnlyTheCapitalIsOpen() {
        let rows = CityTownRow.rows(facts())
        XCTAssertEqual(rows.filter(\.open).map(\.id), ["oslo"])
        XCTAssertEqual(rows.filter(\.canChoose).map(\.id), ["oslo"])
    }

    func testAClosedTownCannotBeChosenAndSaysWhenItOpens() throws {
        let rows = CityTownRow.rows(facts())
        let bergen = try XCTUnwrap(rows.town("bergen"))
        XCTAssertFalse(bergen.canChoose)
        XCTAssertEqual(CityTownText.detail(bergen, date: date), "Opens when Oslo is full")
        XCTAssertEqual(CityTownText.detail(try XCTUnwrap(rows.town("trondheim")), date: date), "Opens when Bergen is full")
        XCTAssertEqual(rows.landing("bergen"), "oslo")
        XCTAssertEqual(rows.shown("bergen", asked: true), "oslo")
    }

    func testAnAnnouncedTownSaysItsDate() throws {
        let rows = CityTownRow.rows(facts(), reads: try answer(open: ["oslo"], next: ("bergen", 90)))
        XCTAssertEqual(CityTownText.detail(try XCTUnwrap(rows.town("bergen")), date: date), "Opens day 90")
    }

    func testATownTheServerOpenedCanBeChosen() throws {
        let rows = CityTownRow.rows(facts(), reads: try answer(open: ["oslo", "bergen"]))
        XCTAssertTrue(try XCTUnwrap(rows.town("bergen")).canSettle)
        XCTAssertFalse(try XCTUnwrap(rows.town("trondheim")).canChoose)
        XCTAssertEqual(CityTownText.detail(try XCTUnwrap(rows.town("trondheim")), date: date), "Opens when Bergen is full")
    }

    func testATownWithYourCompanyStays() throws {
        let rows = CityTownRow.rows(facts(business: "bergen"))
        let bergen = try XCTUnwrap(rows.town("bergen"))
        XCTAssertTrue(bergen.canSettle)
        XCTAssertFalse(bergen.open)
        XCTAssertEqual(CityTownText.detail(bergen, date: date), "1 business \u{00B7} Opens when Oslo is full")
        XCTAssertEqual(rows.landing("bergen"), "bergen")
    }

    func testAHomeInAClosedTownCanStillBeOpenedButNothingNewStartsThere() throws {
        let rows = CityTownRow.rows(facts(home: "bergen"))
        XCTAssertEqual(rows.shown("bergen", asked: false), "oslo")
        XCTAssertEqual(rows.shown("bergen", asked: true), "bergen")
        XCTAssertEqual(rows.landing("bergen"), "oslo")
        XCTAssertTrue(try XCTUnwrap(rows.town("bergen")).canChoose)
    }

    func testTheRowSaysOnlyWhatIsThere() {
        var fact = facts()[0]
        XCTAssertEqual(CityTownText.parts(fact), ["Your home", "Capital"])
        fact.businesses = 1
        fact.properties = 2
        XCTAssertEqual(CityTownText.parts(fact), ["Your home", "Capital", "1 business", "2 properties"])
        let empty = CityTownRow(fact: CityTownFact(id: "bergen", countryCode: "NO", name: "Bergen"), opening: .open)
        XCTAssertEqual(CityTownText.detail(empty, date: date), "You have nothing here yet")
    }

    func testANewGameOffersTheCapitalFirst() throws {
        for code in ["NO", "UK", "CA"] {
            let engine = try GameEngine.newGame(countryCode: code, playerName: "Tester", seed: 1)
            let rows = CityTownRow.rows(engine.cityTownFacts()).forFounding(home: code)
            XCTAssertEqual(rows.filter(\.open).map(\.id), [code == "CA" ? "ott" : code == "NO" ? "oslo" : "lon"], code)
        }
    }

    func testACompanyInAClosedTownIsCountedFromTheSave() throws {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", cityID: "bergen", seed: 4242, story: .fresh, tradeID: "cafe")
        let bergen = try XCTUnwrap(CityTownRow.rows(engine.cityTownFacts()).town("bergen"))
        XCTAssertEqual(CityTownText.detail(bergen, date: date), "Your home \u{00B7} 1 business \u{00B7} Opens when Oslo is full")
        XCTAssertTrue(bergen.canSettle)
    }
}
