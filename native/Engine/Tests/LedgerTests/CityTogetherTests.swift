import Foundation
import XCTest
@testable import Property

final class CityTogetherTests: XCTestCase {
    func testAShopRentStaysBetweenHalfAndTwiceTheSuggestion() {
        XCTAssertEqual(CityCentre.rentRange(suggested: 30_000), 15_000...60_000)
        XCTAssertEqual(CityCentre.rentRange(suggested: 101), 51...202)
    }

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
                                  funders: [CityFunder(name: "A", amount: 71_250, mine: false, state: false), CityFunder(name: "B", amount: 23_750, mine: true, state: false)],
                                  stateShare: 0, owned: false, owner: nil, mine: false, audience: .open, ventureID: nil)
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

    func testAnUnstartedPublicProjectAlreadyCountsTheStateShare() {
        var funding = CityFunding(fundingID: nil, kind: "mill", label: "Old mill", placeID: "p", target: 100_000, minPledge: 10_000, raised: 0,
                                  status: .unstarted, expiresAt: nil, readyAt: nil, funders: [], stateShare: 50_000, owned: false, owner: nil, mine: false, audience: .open, ventureID: nil)
        funding.countryCode = "NO"
        funding.cityID = "oslo"
        XCTAssertEqual(funding.remaining, 50_000)
        XCTAssertEqual(funding.id, "mill.NO.oslo")
        XCTAssertFalse(funding.accepts(50_001))
        XCTAssertFalse(funding.canInvite)
    }

    func testALenderGetsTheSameShareOfTheSaleAsTheServerPays() {
        let round = CityFunding(fundingID: "f", kind: "building", label: "Large building", placeID: "p", target: 1_000, minPledge: 10, raised: 0,
                                status: .open, expiresAt: 1, readyAt: nil, funders: [], stateShare: 0, owned: true, owner: "Ann", mine: false, audience: .friends, ventureID: "v",
                                cost: 1_000, builderFee: 0, landValue: 500)
        XCTAssertEqual(round.lenderReturn(lend: 1_000, sale: 3_000), CityVentureSplit.of(net: 3_000, loan: 1_000, landValue: 500, work: 0).lender)
        XCTAssertEqual(round.lenderReturn(lend: 250, sale: 800), 200)
        XCTAssertEqual(round.lenderReturn(lend: 0, sale: 3_000), 0)
        XCTAssertEqual(round.ref, "f")
    }

    func testTheBadgeTierFollowsTheTotalGiven() {
        let badge = CityFunderBadge(playerID: "a", tier: .bronze, given: 20_000, projects: 1, bronze: 10_000, silver: 500_000, gold: 5_000_000)
        XCTAssertEqual(badge.tier(total: 9_999), nil)
        XCTAssertEqual(badge.tier(total: 520_000), .silver)
        XCTAssertEqual(badge.tier(total: 6_000_000), .gold)
        XCTAssertEqual(badge.next, .silver)
    }

    func testTheServerBuildsWithTheSameMaterialsAndBuildersAsTheGame() throws {
        let native = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sql = try String(contentsOf: native.deletingLastPathComponent().appendingPathComponent("supabase/migrations/0300_together_base.sql"), encoding: .utf8)
        let data = try Data(contentsOf: native.appendingPathComponent("Engine/Sources/Property/Resources/buildings.json"))
        let tuning = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let kinds = try XCTUnwrap(tuning["kinds"] as? [String: [String: Any]])
        func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? -1 }
        XCTAssertTrue(sql.contains("('buildCrewWeek', \(Int(number(tuning["crewWeeklyWage"]))))"))
        if let height = tuning["height"] as? [String: Any] {
            XCTAssertTrue(sql.contains("('buildFreeFloors', \(Int(number(height["freeFloors"]))))"))
            XCTAssertTrue(sql.contains("('buildHeightPermille', \(Int((number(height["sharePerFloor"]) * 1000).rounded())))"))
        }
        var rows = 0
        for line in sql.split(separator: "\n") where line.hasPrefix("  ('") && line.contains("'{") {
            let parts = line.split(separator: "'")
            let name = String(parts[1])
            let figures = parts[2].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            let materials = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(parts[3].utf8)) as? [String: NSNumber])
            let kind = try XCTUnwrap(kinds[name])
            let permit = try XCTUnwrap(kind["permit"] as? [String: Any])
            XCTAssertEqual(figures, [number(kind["fixedWeeks"]), number(kind["weeksPerFloor"]), number(kind["crewSize"]), number(permit["fee"])], name)
            XCTAssertEqual(materials.mapValues(\.doubleValue), (kind["materialsPerFloor"] as? [String: NSNumber])?.mapValues(\.doubleValue), name)
            rows += 1
        }
        XCTAssertEqual(rows, kinds.count)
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
