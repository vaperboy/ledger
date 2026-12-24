import XCTest
@testable import Property

final class CityTogetherTests: XCTestCase {
    private func unit(_ n: Int, _ company: String?, rent: Int = 100) -> CityCentreUnit {
        CityCentreUnit(unit: n, anchor: n == 0, m2: 100, rent: rent, company: company, trade: nil, mine: false)
    }

    func testAnAnchorBringsGuestsToEveryUnit() {
        let without = CityCentre(placeID: "p", name: "Mall", owner: nil, mine: true, anchored: false, units: [unit(0, nil), unit(1, "A"), unit(2, "B")])
        let with = CityCentre(placeID: "p", name: "Mall", owner: nil, mine: true, anchored: true, units: [unit(0, "Food"), unit(1, "A"), unit(2, "B")])
        XCTAssertEqual(without.footfallMille(unit: 1), 1020)
        XCTAssertEqual(with.footfallMille(unit: 1), 1290)
        XCTAssertEqual(with.footfallMille(unit: 0), 1140)
        XCTAssertEqual(without.footfallMille(unit: 0), 1000)
        XCTAssertEqual(with.rentPerPeriod, 300)
        XCTAssertEqual(CityCentre.footfallMille(occupied: 40, anchored: false, isAnchor: false), 1160)
    }

    func testTheSplitRepaysTheLoanThenTheLandThenTheProfit() {
        XCTAssertEqual(CityVentureSplit.of(net: 2000, loan: 1000, landValue: 500, builderShare: 30, lenderShare: 30),
                       CityVentureSplit(owner: 700, builder: 150, lender: 1150))
        XCTAssertEqual(CityVentureSplit.of(net: 800, loan: 1000, landValue: 500, builderShare: 30, lenderShare: 30),
                       CityVentureSplit(owner: 0, builder: 0, lender: 800))
        XCTAssertEqual(CityVentureSplit.of(net: 1200, loan: 1000, landValue: 500, builderShare: 30, lenderShare: 30),
                       CityVentureSplit(owner: 200, builder: 0, lender: 1000))
        for net in [0, 1, 999, 1501, 1_000_003] {
            XCTAssertEqual(CityVentureSplit.of(net: net, loan: 1000, landValue: 500, builderShare: 33, lenderShare: 33).total, net)
        }
    }

    func testSharesNeedEveryoneInTheDeal() {
        XCTAssertTrue(CityVenture.validShares(land: 40, builder: 30))
        XCTAssertFalse(CityVenture.validShares(land: 90, builder: 8))
        XCTAssertFalse(CityVenture.validShares(land: 4, builder: 50))
    }

    func testTheShortListShowsTheNearestNewestFirstAndOnePerPlace() {
        func change(_ place: String, _ kind: CityChange.Kind, _ distance: Int, _ at: Double) -> CityChange {
            CityChange(placeID: place, kind: kind, address: place, distance: distance, at: at, company: nil, trade: nil, owner: nil)
        }
        let list = CityChange.short([change("far", .opened, 1, 90), change("near", .freed, 0, 10), change("near", .forSale, 0, 20), change("next", .sold, 0, 30)], limit: 3)
        XCTAssertEqual(list.map(\.placeID), ["next", "near", "far"])
        XCTAssertEqual(list[1].kind, .forSale)
    }

    func testAStickerLastsUntilItsDay() {
        let won = CityRivalry(id: "r", status: .done, trade: "cafe", mine: "a", theirs: "b", them: nil, myGuests: 9, theirGuests: 3, asked: false, endsAt: 1, won: true, stickerUntil: 100)
        XCTAssertEqual(CityRivalry.stickers([won], now: 99), ["a"])
        XCTAssertTrue(CityRivalry.stickers([won], now: 100).isEmpty)
    }

    func testAPopupQuoteStaysWithinItsWeeks() {
        let quote = CityPopupQuote(kind: .stall, weekly: 200, maxWeeks: 4, refusal: nil)
        XCTAssertEqual(quote.price(weeks: 3), 600)
        XCTAssertEqual(quote.price(weeks: 9), 800)
    }
}
