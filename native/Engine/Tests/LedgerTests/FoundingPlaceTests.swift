import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class FoundingPlaceTests: XCTestCase {
    private func fresh(_ country: String = "UK") throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
    }

    private func free(_ e: GameEngine, trade: String) throws -> [FoundingPlace] {
        let bd = try XCTUnwrap(e.data.catalog[trade])
        let use = try XCTUnwrap(PremisesExtras.wantedPlaceKind(bd))
        let city = e.state.player.cityID
        let read = try XCTUnwrap(e.cityMap(cityID: city, countryCode: e.state.homeCountryCode))
        let need = CityPlaceNeed(trade: trade, use: use, cityID: city, countryCode: e.state.homeCountryCode)
        return read.places.filter { need.keeps($0) && $0.monthlyRent > 0 }.sorted { ($0.monthlyRent, $0.id) < ($1.monthlyRent, $1.id) }.prefix(3).map {
            e.foundingPlace(placeID: $0.id, cityID: city, countryCode: e.state.homeCountryCode, address: $0.place.address, monthlyRent: $0.monthlyRent, price: $0.price)
        }
    }

    private func needsPlace(_ e: GameEngine, _ trade: String) -> Bool {
        guard let kind = e.data.catalog[trade]?.premisesKind else { return false }
        return kind != "none" && kind != "home"
    }

    private func size(_ e: GameEngine, _ trade: String) throws -> Double {
        let city = try XCTUnwrap(e.homeCountry.city(e.state.player.cityID))
        let bd = try XCTUnwrap(e.data.catalog[trade])
        return e.affordableStartSize(tradeID: trade, cityID: city.id) ?? CompanySetup.recommendedSize(bd, city: city)
    }

    func testTheStartingMoneyCoversAFirstPlaceForEveryStarterTrade() throws {
        for country in ["UK", "NO"] {
            let e = try fresh(country)
            for trade in TradeUnlocks.starterIDs {
                let city = e.state.player.cityID
                let size = try size(e, trade)
                guard needsPlace(e, trade) else {
                    XCTAssertNil(e.firstRunQuote(tradeID: trade, cityID: city, size: size, pick: nil, choices: SetupChoices())?.refusal, "\(country) \(trade)")
                    continue
                }
                let places = try free(e, trade: trade)
                XCTAssertFalse(places.isEmpty, "\(country) \(trade): no free place on the map")
                let affordable = places.contains { spot in
                    e.firstRunQuote(tradeID: trade, cityID: city, size: size, pick: .onMap(spot, buy: false), choices: SetupChoices())?.refusal == nil
                }
                XCTAssertTrue(affordable, "\(country) \(trade): none of the cheapest places can be rented")
            }
        }
    }

    func testBuyingEitherWorksOrSaysWhatIsMissing() throws {
        let e = try fresh()
        for trade in TradeUnlocks.starterIDs where needsPlace(e, trade) {
            let spot = try XCTUnwrap(try free(e, trade: trade).first, trade)
            let order = FoundingOrder(tradeID: trade, cityID: e.state.player.cityID, size: try size(e, trade), name: nil, pick: .onMap(spot, buy: true))
            if case .refused(let why)? = e.premisesChoiceRefusal(order) { XCTAssertFalse(why.isEmpty, trade) }
        }
    }

    func testFoundingOnTheMapTakesThatPlaceAndTheTutorialGoesOn() throws {
        var e = try fresh()
        let spot = try XCTUnwrap(try free(e, trade: "cafe").first)
        let city = e.state.player.cityID
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: try size(e, "cafe"), pick: .onMap(spot, buy: false)))
        let option = try XCTUnwrap(plan.options.first { $0.index == NewCompanyPlan.Pick.mapIndex })
        XCTAssertEqual(option.name, spot.address)
        XCTAssertEqual(option.monthlyRent, Double(spot.monthlyRent), accuracy: Double(spot.monthlyRent) * 0.05)
        XCTAssertEqual(plan.pick?.listingIndex, NewCompanyPlan.Pick.mapIndex)
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: try size(e, "cafe"), name: nil, pick: .onMap(spot, buy: false)) else {
            return XCTFail("not founded")
        }
        XCTAssertEqual(out.premises, .ok)
        XCTAssertEqual(e.state.cityRecord(placeID: spot.placeID)?.usedBy, out.companyID)
        XCTAssertEqual(e.tutorialStep, .pickProduct)
    }

    func testATakenPlaceIsRefusedAndNoMoneyMoves() throws {
        var e = try fresh()
        var spot = try XCTUnwrap(try free(e, trade: "cafe").first)
        spot.placeID = "UK.nowhere.0"
        let cash = e.state.cash
        let city = e.state.player.cityID
        guard case .failure = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: try size(e, "cafe"), name: nil, pick: .onMap(spot, buy: false)) else {
            return XCTFail("founded on a place that does not exist")
        }
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertTrue(e.state.companies.isEmpty)
    }
}
