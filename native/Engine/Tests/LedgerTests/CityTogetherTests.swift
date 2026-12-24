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
        XCTAssertEqual(CityVentureSplit.of(net: 4000, loan: 1000, landValue: 1000, work: 1000),
                       CityVentureSplit(owner: 1668, builder: 666, lender: 1666))
        XCTAssertEqual(CityVentureSplit.of(net: 800, loan: 1000, landValue: 500, work: 900),
                       CityVentureSplit(owner: 0, builder: 0, lender: 800))
        XCTAssertEqual(CityVentureSplit.of(net: 1200, loan: 1000, landValue: 500, work: 900),
                       CityVentureSplit(owner: 200, builder: 0, lender: 1000))
        for net in [0, 1, 999, 1501, 1_000_003, 900_000_000_000] {
            XCTAssertEqual(CityVentureSplit.of(net: net, loan: 112_000_000_000, landValue: 50_000_000_000, work: 100_000_000_000).total, net)
        }
    }

    func testSharesNeedEveryoneInTheDeal() {
        let split = CityVentureSplit.of(net: 10_000, loan: 1120, landValue: 500, work: 1000)
        XCTAssertGreaterThan(split.builder, 0)
        XCTAssertGreaterThan(split.lender, 1120)
        XCTAssertGreaterThan(split.owner, 500)
        XCTAssertEqual(CityVentureSplit.of(net: 10_000, loan: 1120, landValue: 500, work: 0).builder, 0)
    }

    func testAFundingProjectTakesPledgesUntilItsTarget() {
        var funding = CityFunding(fundingID: "f", kind: "mill", label: "Old mill", placeID: "p", target: 100_000, minPledge: 10_000, raised: 95_000,
                                  status: .open, expiresAt: 1, readyAt: nil,
                                  funders: [CityFunder(name: "A", amount: 71_250, mine: false), CityFunder(name: "B", amount: 23_750, mine: true)])
        XCTAssertEqual(funding.smallestPledge, 5000)
        XCTAssertTrue(funding.accepts(5000))
        XCTAssertFalse(funding.accepts(5001))
        XCTAssertFalse(funding.accepts(4999))
        XCTAssertEqual(funding.shareMille(of: funding.myPledge), 250)
        XCTAssertTrue(funding.canWithdraw)
        funding.status = .funded
        XCTAssertFalse(funding.accepts(5000))
        XCTAssertFalse(funding.canWithdraw)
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
