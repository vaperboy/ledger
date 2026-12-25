import XCTest
import GameCore
import Simulation

final class GoldDealsTests: XCTestCase {
    private let season: Int = SeasonCatalog.number(onDay: SeasonCatalog.startDay(of: 2).map { $0 + 3 } ?? 0) ?? 2
    private var today: Int { (SeasonCatalog.startDay(of: 2) ?? 0) + 3 }

    func testDealsAreTheSameForEveryoneAllDayAndChangeBetweenDays() {
        let a: [String] = GoldDeals.daily(day: today, today: today).map { $0.id }
        XCTAssertEqual(a, GoldDeals.daily(day: today, today: today).map { $0.id })
        XCTAssertEqual(a.count, GoldDeals.dealCount)
        XCTAssertEqual(Set(a).count, a.count)
        let week: [[String]] = (1...7).map { GoldDeals.daily(day: today + $0, today: today).map { $0.id } }
        XCTAssertTrue(week.contains { $0 != a })
    }

    func testEveryDiscountIsRealAndPricesNeverReachZero() {
        for d in 0..<40 {
            for deal in GoldDeals.daily(day: today + d, today: today) {
                XCTAssertTrue(GoldDeals.dealPercents.contains(deal.percent))
                XCTAssertEqual(deal.basePrice, StoreRotation.price(deal.item))
                XCTAssertLessThan(deal.price, deal.basePrice)
                XCTAssertGreaterThan(deal.price, 0)
                XCTAssertEqual(deal.price, GoldDeals.discounted(deal.basePrice, percent: deal.percent))
            }
        }
    }

    func testDealPriceValidationRefusesInventedDiscountsAndOtherDays() {
        let deal: StoreDeal = GoldDeals.daily(day: today, today: today)[0]
        XCTAssertEqual(GoldDeals.dealPrice(id: deal.id, day: today, today: today), deal.price)
        XCTAssertNotEqual(GoldDeals.dealPrice(id: deal.id, day: today, today: today), deal.basePrice)
        XCTAssertNil(GoldDeals.dealPrice(id: "not.an.item", day: today, today: today))
        let tomorrow: Set<String> = Set(GoldDeals.daily(day: today + 1, today: today).map { $0.id })
        if !tomorrow.contains(deal.id) { XCTAssertNil(GoldDeals.dealPrice(id: deal.id, day: today + 1, today: today)) }
    }

    func testOwnedItemsAreNeverOffered() {
        let all: [StoreDeal] = GoldDeals.daily(day: today, today: today)
        let owned: Set<String> = [all[0].id]
        XCTAssertFalse(GoldDeals.daily(day: today, today: today, owned: owned).contains { $0.id == all[0].id })
        XCTAssertNil(GoldDeals.dealPrice(id: all[0].id, day: today, today: today, owned: owned))
        let pick: SeasonPick = GoldDeals.seasonPicks(season: season, today: today)[0]
        XCTAssertFalse(GoldDeals.seasonPicks(season: season, today: today, owned: [pick.id]).contains { $0.id == pick.id })
    }

    func testDealsNeverRepeatTheSeasonPicks() {
        let picks: Set<String> = Set(GoldDeals.seasonPicks(season: season, today: today).map { $0.id })
        XCTAssertEqual(picks.count, GoldDeals.seasonPickCount)
        for d in 0..<30 { XCTAssertTrue(Set(GoldDeals.daily(day: today + d, today: today).map { $0.id }).isDisjoint(with: picks)) }
    }

    func testBundlePriceAccountsForOwnedItems() throws {
        let full: ItemBundle = try XCTUnwrap(GoldDeals.itemBundles(day: today, today: today).first)
        XCTAssertEqual(full.items.count, GoldDeals.bundleSize)
        XCTAssertEqual(full.singlesPrice, full.items.reduce(0) { $0 + (StoreRotation.price($1) ?? 0) })
        XCTAssertEqual(full.price, GoldDeals.discounted(full.singlesPrice, percent: GoldDeals.bundlePercent))
        XCTAssertLessThan(full.price, full.singlesPrice)
        let part: ItemBundle = try XCTUnwrap(GoldDeals.itemBundle(full.kind, day: today, today: today, owned: [full.items[0].id]))
        XCTAssertEqual(part.items.count, full.items.count - 1)
        XCTAssertFalse(part.items.contains { $0.id == full.items[0].id })
        XCTAssertLessThan(part.price, full.price)
        let nearly: Set<String> = Set(full.items.dropLast().map { $0.id })
        XCTAssertNil(GoldDeals.itemBundle(full.kind, day: today, today: today, owned: nearly))
    }

    func testBundlesHoldOnlyEligibleItemsAndChangeByWeek() {
        let eligible: Set<String> = Set(StoreRotation.eligible(today: today).map { $0.id })
        for b in GoldDeals.itemBundles(day: today, today: today) {
            XCTAssertTrue(b.items.allSatisfy { eligible.contains($0.id) && (b.isMatching || $0.item.kind == b.kind) }, b.id)
        }
        let sameWeek: [String] = GoldDeals.itemBundles(day: today, today: today).flatMap { $0.items.map { $0.id } }
        XCTAssertEqual(sameWeek, GoldDeals.itemBundles(day: today - today % 7 + 6, today: today).flatMap { $0.items.map { $0.id } })
        let later: [[String]] = (1...6).map { GoldDeals.itemBundles(day: today + 7 * $0, today: today).flatMap { $0.items.map { $0.id } } }
        XCTAssertTrue(later.contains { $0 != sameWeek })
    }

    func testStarterPackIsCheaperThanItsPartsAndHoldsOnlyExistingBoxes() {
        let s: StarterPack = GoldDeals.starter
        XCTAssertEqual(s.singlesPrice, s.boxes.reduce(0) { $0 + $1.kind.price * $1.count })
        XCTAssertLessThan(s.price, s.singlesPrice)
        XCTAssertEqual(s.price, GoldDeals.discounted(s.singlesPrice, percent: GoldDeals.starterPercent))
        XCTAssertTrue(s.boxes.allSatisfy { $0.kind.isPaid && !$0.kind.isEvent })
    }

    func testSeasonPicksEndWithTheSeasonAndChangeNextSeason() {
        let first: Int = SeasonCatalog.startDay(of: 2) ?? 0
        let last: Int = first + SeasonPass.seasonDays - 1
        XCTAssertEqual(GoldDeals.daysLeft(today: first), SeasonPass.seasonDays)
        XCTAssertEqual(GoldDeals.daysLeft(today: last), 1)
        XCTAssertEqual(GoldDeals.seasonNumber(today: last), 2)
        XCTAssertEqual(GoldDeals.seasonNumber(today: last + 1), 3)
        XCTAssertEqual(GoldDeals.daysLeft(today: last + 1), SeasonPass.seasonDays)
        let now: [String] = GoldDeals.seasonPicks(season: 2, today: last).map { $0.id }
        let next: [String] = GoldDeals.seasonPicks(season: 3, today: last + 1).map { $0.id }
        XCTAssertNotEqual(now, next)
        XCTAssertNil(GoldDeals.limitedPrice(id: now[0], today: last + 1).flatMap { next.contains(now[0]) ? nil : $0 })
    }
}
