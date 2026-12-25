import XCTest
import GameCore
@testable import Simulation

final class MonetisationD111Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testTheSixPacksAreTheDecidedOnesAndNoPackGivesLessPerDollarThanASmallerOne() {
        XCTAssertEqual(GoldStore.packs.map { $0.priceCents }, [199, 499, 999, 1_999, 4_999, 9_999])
        XCTAssertEqual(GoldStore.packs.map { $0.gold }, [20, 55, 120, 260, 700, 1_500])
        for (small, big) in zip(GoldStore.packs, GoldStore.packs.dropFirst()) {
            XCTAssertGreaterThanOrEqual(GoldStore.goldPerUnit(big), GoldStore.goldPerUnit(small), big.id)
        }
    }

    func testTheFirstOfEachSizeIsDoubleAndOnlyOnceForThatSize() throws {
        let pouch: GoldPack = try XCTUnwrap(GoldStore.packs.first)
        let purse: GoldPack = GoldStore.packs[1]
        XCTAssertEqual(GoldStore.totalGold(pouch, firstPurchase: true), 40)
        XCTAssertEqual(GoldStore.totalGold(pouch, firstPurchase: false), 20)
        let used: Set<String> = [PurchaseCatalog.productID(.goldPack(pouch.id))]
        XCTAssertFalse(GoldStore.isFirst(pouch, doubled: used))
        XCTAssertTrue(GoldStore.isFirst(purse, doubled: used))
        XCTAssertEqual(GoldWallet(balance: 0).shortfall(for: 40, purpose: .box)?.suggestedPack(doubled: used)?.id, pouch.id == "" ? nil : purse.id)
    }

    func testTheStarterPackIsOneProductWithThirtyGold() {
        XCTAssertEqual(PurchaseCatalog.productID(.starterPack), "com.ledger.starter.pack")
        XCTAssertEqual(PurchaseCatalog.goldGranted(.starterPack, firstPurchase: true), 30)
        XCTAssertGreaterThan(30.0 / 0.99, GoldStore.goldPerUnit(GoldStore.packs[0]))
    }

    func testEveryProductIDIsUnique() {
        XCTAssertEqual(Set(PurchaseCatalog.allProductIDs).count, PurchaseCatalog.allProductIDs.count)
        XCTAssertEqual(PurchaseCatalog.allProductIDs.count, 13)
    }

    func testArtThatIsNotReadyStaysOutOfTheGame() {
        for id in [PlanPerks.starterLook, PlanPerks.founderStyle, PlanPerks.founderCard] {
            XCTAssertNil(GoldCosmetics.cosmetic(id), id)
        }
        XCTAssertFalse(GoldCosmetics.isReady(.object(["artReady": .bool(false)])))
        XCTAssertTrue(GoldCosmetics.isReady(.object(["artReady": .bool(true)])))
        XCTAssertTrue(GoldCosmetics.isReady(.object([:])))
    }

    func testSeasonOneStartsInJanuaryAndEverySeasonLastsNinetyDays() {
        XCTAssertEqual(SeasonPass.seasonDays, 90)
        XCTAssertEqual(SeasonCatalog.defaultFirstSeasonStart, SeasonCatalog.eraDay(year: 2027, month: 1, day: 1))
        XCTAssertEqual(SeasonCatalog.startDay(of: 2), SeasonCatalog.eraDay(year: 2027, month: 4, day: 1))
    }

    func testEverySeasonGivesAtLeastThreeHundredGoldOnThePremiumTrack() {
        XCTAssertEqual(SeasonCatalog.all.count, 3)
        for season in SeasonCatalog.all {
            let gold: Int = season.rewards.filter { $0.premium && $0.kind == .gold }.reduce(0) { $0 + $1.amount }
            XCTAssertGreaterThanOrEqual(gold, 300, season.name)
        }
        XCTAssertEqual(GoldStore.seasonLevels.name, "Season Pass + 10 tiers")
    }

    func testAPlanHolderDoublesOncePerRealWeekWithoutAnAd() {
        let life = EntitlementSnapshot(owned: [.pro])
        var ledger = AdLedger()
        XCTAssertTrue(AdPolicy.canUsePlanDouble(realWeek: 100, grantCashThisWeek: 10, entitlements: life, now: now, ledger))
        AdPolicy.recordPlanDouble(realWeek: 100, &ledger)
        XCTAssertFalse(AdPolicy.canUsePlanDouble(realWeek: 100, grantCashThisWeek: 10, entitlements: life, now: now, ledger))
        XCTAssertFalse(AdPolicy.canUsePlanDouble(realWeek: 99, grantCashThisWeek: 10, entitlements: life, now: now, ledger))
        XCTAssertTrue(AdPolicy.canUsePlanDouble(realWeek: 101, grantCashThisWeek: 10, entitlements: life, now: now, ledger))
        XCTAssertFalse(AdPolicy.canUsePlanDouble(realWeek: 101, grantCashThisWeek: 10, entitlements: .free, now: now, ledger))
        XCTAssertFalse(AdPolicy.canUsePlanDouble(realWeek: 101, grantCashThisWeek: 10,
                                                 entitlements: EntitlementSnapshot(passExpires: now.addingTimeInterval(60)), now: now, ledger))
        XCTAssertFalse(AdPolicy.canOfferRewardedDouble(week: 9, grantCashThisWeek: 10, entitlements: life, now: now, ledger))
    }

    func testAnOldAdLedgerStillLoads() throws {
        let old: AdLedger = try JSONDecoder().decode(AdLedger.self, from: Data("{\"sessionsToday\":2}".utf8))
        XCTAssertNil(old.planDoubleRealWeek)
        XCTAssertEqual(old.sessionsToday, 2)
    }

    func testBoughtMoneyIsNotGrowthInTheRace() throws {
        XCTAssertEqual(FriendRace.growth(base: 1_000, now: 1_500, bought: 500), 0)
        XCTAssertEqual(FriendRace.growth(base: 1_000, now: 1_650, bought: 500), 0.1)
        XCTAssertEqual(FriendRace.growth(base: 1_000, now: 1_100), 0.1)
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5)
        XCTAssertEqual(MoneyPacks.bought(e.state), 0)
        let paid: Double = try XCTUnwrap(e.claimMoneyPack(MoneyPacks.packs[0].id, claimID: "a"))
        XCTAssertEqual(MoneyPacks.bought(e.state), paid)
        _ = e.claimMoneyPack(MoneyPacks.free.id, claimID: "b")
        XCTAssertEqual(MoneyPacks.bought(e.state), paid)
    }
}
