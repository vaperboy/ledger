import XCTest
import GameCore
import Finance
import Property
import Simulation
@testable import Ledger

@MainActor
final class LandScreensTests: XCTestCase {

    private func engine() throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in Payments.playerReceives(&s, 500_000_000, label: "Test funds") }
        return e
    }

    func testACityMapIsTheSameEveryTimeAndDiffersBetweenCities() {
        XCTAssertEqual(BuildMapLayout.districts(city: "london"), BuildMapLayout.districts(city: "london"))
        XCTAssertEqual(BuildMapLayout.blocks(city: "london"), BuildMapLayout.blocks(city: "london"))
        XCTAssertNotEqual(BuildMapLayout.districts(city: "london"), BuildMapLayout.districts(city: "oslo"))
        XCTAssertEqual(BuildMapLayout.districts(city: "oslo").map(\.name), ["Centre", "Old Town", "Riverside", "Outskirts"])
    }

    func testEveryMarkerStandsInsideItsOwnDistrict() {
        for city in ["london", "oslo", "new-york", "tokyo"] {
            let districts = BuildMapLayout.districts(city: city)
            let items: [BuildMapItem] = BuildMapLayout.districtNames.flatMap { name in
                (0..<3).map { BuildMapItem(id: "\(name)-\($0)", district: name, family: "flats") }
            }
            let markers = BuildMapLayout.markers(items, city: city)
            XCTAssertEqual(markers.count, 12)
            for marker in markers {
                let district = districts.first { $0.name == marker.district }
                XCTAssertTrue(BuildMapLayout.contains(district?.points ?? [], marker.point), "\(city) \(marker.id)")
            }
        }
    }

    func testACrowdedDistrictIsGroupedWithACount() {
        let items: [BuildMapItem] = (0..<9).map { BuildMapItem(id: "\($0)", district: "Centre", family: $0 < 5 ? "flats" : ($0 < 7 ? "shop" : ($0 < 8 ? "house" : "office"))) }
        let markers = BuildMapLayout.markers(items, city: "london")
        XCTAssertEqual(markers.count, BuildMapLayout.perDistrict)
        XCTAssertEqual(markers.map(\.count), [5, 2, 2])
        XCTAssertEqual(markers.flatMap(\.itemIDs).count, items.count)
    }

    func testDayBoxesFollowTheTerm() {
        let short = ContractDayBoxes(termDays: 130, daysLeft: 88)
        XCTAssertEqual(short.count, 130)
        XCTAssertEqual(short.filled, 42)
        XCTAssertEqual(short.daysEach, 1)
        let long = ContractDayBoxes(termDays: 365, daysLeft: 300)
        XCTAssertEqual(long.daysEach, 3)
        XCTAssertLessThanOrEqual(long.count, ContractDayBoxes.mostBoxes)
        XCTAssertEqual(long.filled, 21)
        let paid = ContractDayBoxes(termDays: 365, daysLeft: 0)
        XCTAssertEqual(paid.filled, paid.count)
    }

    func testAUnitGridNeverDrawsMoreThanSixtySquares() {
        XCTAssertEqual(UnitGrid(total: 24, taken: 22).cells, 24)
        XCTAssertEqual(UnitGrid(total: 24, taken: 22).filled, 22)
        let big = UnitGrid(total: 900, taken: 450)
        XCTAssertLessThanOrEqual(big.cells, UnitGrid.mostCells)
        XCTAssertEqual(big.filled, big.cells / 2)
        XCTAssertEqual(UnitGrid(total: 0, taken: 0).cells, 0)
    }

    func testLandPricesShownAreTheEngineOffers() throws {
        let e = try engine()
        let city = e.homeBuildCityID
        let shown = BuyLandSummary.make(e, city: city, kind: .house, district: "Outskirts")
        XCTAssertEqual(shown.offers.map(\.price), e.plotOffers(cityID: city, kind: .house).map(\.price))
        let page = LandPlotSummary.make(e, city: city, district: "Outskirts", kind: .house)
        let quote = try e.quotePlotContract(cityID: city, district: "Outskirts", intendedKind: .house).get()
        XCTAssertEqual(page.price, quote.cashPrice)
        XCTAssertEqual(page.costs.count, quote.lines.count)
    }

    func testTheDesignShowsTheEngineQuote() throws {
        var e = try engine()
        let ref = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        let shown = DesignFigures.make(e, plot: ref.id, kind: .house, floors: 1, luxury: 2)
        let quote = try e.quoteConstructionContract(plot: ref, kind: .house, floors: shown.floors, luxury: 2).get()
        XCTAssertEqual(shown.price, quote.cashPrice)
        XCTAssertEqual(shown.days, quote.buildDays)
        XCTAssertEqual(shown.capacity, quote.capacity)
        let who = WhoBuildsSummary.make(e, purchase: .construction(plot: ref.id, kind: .house, floors: shown.floors, luxury: 2))
        XCTAssertEqual(who.contractPrice, quote.cashPrice)
    }

    func testTheBuildFlowChoosesNothingAndOffersEveryKindOnce() throws {
        var e = try engine()
        let ref = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        let shown = BuildWhatSummary.make(e, plot: ref.id, placeID: nil)
        XCTAssertNil(shown.wanted)
        XCTAssertEqual(shown.cards.count + shown.refused.count, BuildingKind.allCases.count)
        XCTAssertEqual(Set(BuildGroup.allCases.flatMap(\.kinds)), Set(BuildingKind.allCases))
        let pay = BuildPaySummary.make(e, plot: ref.id, kind: .house, floors: 1, luxury: 1)
        let once = try XCTUnwrap(pay.once)
        let daily = try XCTUnwrap(pay.daily)
        XCTAssertLessThan(once.contractPrice, daily.contractPrice)
    }

    func testSiteStepsFollowThePermitAndProgress() throws {
        var e = try engine()
        let ref = try e.buyPlot(cityID: e.homeBuildCityID, district: "Outskirts", intendedKind: .house).get()
        _ = try e.signConstructionContract(plot: ref, kind: .house, floors: 1).get()
        let project = try XCTUnwrap(e.buildOverview().projects.first)
        XCTAssertEqual(project.stages.first?.kind, .permit)
        XCTAssertEqual(project.currentStage?.status, .now)
        XCTAssertEqual(SiteSteps.look(project, standing: 0), .site(stage: .permit, floor: 1, progress: 0))
        XCTAssertEqual(SiteSteps.drawnFloors(project, standing: 0), 1)
        XCTAssertEqual(SiteSteps.priceChange(0.061), "Up 6%")
        XCTAssertEqual(SiteSteps.priceChange(0), "No change")
    }

    func testLongAmountsAreShortened() throws {
        let e = try engine()
        let cur = e.homeCurrency
        XCTAssertEqual(BuildText.money(1_000, cur), cur.amount(1_000))
        XCTAssertEqual(BuildText.money(5_000_000_000, cur), cur.compact(5_000_000_000))
    }

    func testTappingYourPublishedUnusedPlotOpensItInAirStay() throws {
        let store = GameStore()
        var e = try engine()
        e.settleCity()
        let read = try XCTUnwrap(e.cityMap())
        let free = try XCTUnwrap(read.places.first { $0.status == .free && $0.place.kind == .emptyPlot && $0.offer == nil })
        let ref = try XCTUnwrap(e.buyCityPlace(placeID: free.id, cityID: read.cityID, countryCode: read.countryCode, price: free.price).ref)
        let mine = try XCTUnwrap(e.cityMap(cityID: read.cityID)?.place(free.id))
        store.engine = e
        XCTAssertNil(store.cityListingRequest(mine))
        let use = try XCTUnwrap(e.plotUses(ref).first { $0.blocked == nil })
        try e.letPlot(ref, use: use.use, monthlyRent: use.fairRent * 0.8).get()
        store.engine = e
        let listed = try XCTUnwrap(e.cityMap(cityID: read.cityID)?.place(free.id))
        let row = try XCTUnwrap(store.publishedListing(ref))
        XCTAssertEqual(store.cityListingRequest(listed), .airStayLetting(row.id))
    }

    private func norway() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 4242)
    }

    private func answer(open: [String]) throws -> [String: CityCountryRead] {
        let towns = ["oslo", "bergen", "trondheim", "stavanger"].map { "{\"city\":\"\($0)\",\"open\":\(open.contains($0))}" }.joined(separator: ",")
        let json = "{\"country\":\"NO\",\"next\":null,\"cities\":[\(towns)]}"
        return ["NO": try JSONDecoder().decode(CityCountryRead.self, from: Data(json.utf8))]
    }

    func testOfflineEveryPickerOffersTheCapitalOnly() throws {
        let e = try norway()
        let map = BuildCityChoice.forMap(BuildRootSummary.make(e), rows: CityTownRow.rows(e.cityTownFacts()))
        XCTAssertEqual(map.filter(\.choosable).map(\.id), ["oslo"])
        XCTAssertEqual(BuyLandSummary.make(e, city: "", kind: .house, district: "Outskirts").cities.filter(\.choosable).map(\.id), ["oslo"])
        let found = FoundCompanySummary.make(e, draft: NewCompanyDraft(tradeID: "", cityID: "oslo", name: "", pick: nil), estimates: [:])
        XCTAssertEqual(found.cities.filter(\.choosable).map(\.id), ["oslo"])
    }

    func testAClosedTownCannotBePickedAndSaysWhenItOpens() throws {
        let e = try norway()
        let shown = BuyLandSummary.make(e, city: "bergen", kind: .house, district: "Outskirts")
        XCTAssertEqual(shown.city, "oslo")
        let bergen = try XCTUnwrap(shown.cities.first { $0.id == "bergen" })
        XCTAssertFalse(bergen.choosable)
        XCTAssertEqual(bergen.detail, "Opens when Oslo is full")
    }

    func testATownTheServerOpenedCanBePicked() throws {
        let e = try norway()
        let shown = BuyLandSummary.make(e, city: "bergen", kind: .house, district: "Outskirts", reads: try answer(open: ["oslo", "bergen"]))
        XCTAssertEqual(shown.city, "bergen")
        XCTAssertEqual(shown.cities.filter(\.choosable).map(\.id), ["oslo", "bergen"])
    }

    func testATownWithYourCompanyStaysAndSaysSo() throws {
        let e = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", cityID: "bergen", seed: 4242, story: .fresh, tradeID: "cafe")
        let map = BuildCityChoice.forMap(BuildRootSummary.make(e), rows: CityTownRow.rows(e.cityTownFacts()))
        let bergen = try XCTUnwrap(map.first { $0.id == "bergen" })
        XCTAssertTrue(bergen.choosable)
        XCTAssertEqual(bergen.detail, "Your home \u{00B7} 1 business \u{00B7} Opens when Oslo is full")
    }
}
