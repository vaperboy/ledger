import XCTest
import GameCore
import Businesses
@testable import Simulation

final class PlanPerksTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private static let native: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func avatars() throws -> [JSONValue] {
        let url: URL = Self.native.appendingPathComponent("App/Ledger/Resources/Content/avatars/avatars.json")
        return try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url))["avatars"].array
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testProBySubscriptionOrPurchaseOwnsProAndNeitherIsPlusOrFounder() {
        for p in [LedgerProduct.pro, .founder] {
            let e = EntitlementSnapshot(owned: [p])
            XCTAssertTrue(e.ownsPro(), p.rawValue)
            XCTAssertFalse(e.isPlus(now: now), p.rawValue)
        }
        XCTAssertFalse(EntitlementSnapshot(owned: [.pro]).isFounder())
        XCTAssertFalse(LedgerProduct.pro.isSubscription)
        XCTAssertFalse(LedgerProduct.founder.isSubscription)
    }

    func testProForLifeAndFounderOwnEverythingPlusOwns() {
        for p in [LedgerProduct.pro, .founder] {
            let e = EntitlementSnapshot(owned: [p])
            XCTAssertTrue(e.hasPlusPerks(now: now), p.rawValue)
            XCTAssertTrue(e.isAdFree(now: now), p.rawValue)
            for c in PlanPerks.cosmetics(for: .plusYearly) { XCTAssertTrue(PlanPerks.cosmetics(for: p).contains(c), p.rawValue) }
        }
    }

    func testTheRemovedYearlyProCountsAsPlusOnlyWhileItLasts() {
        let lasting = EntitlementSnapshot(owned: [.proYearly], plusExpires: now.addingTimeInterval(1_000))
        XCTAssertTrue(LedgerProduct.proYearly.isPlus)
        XCTAssertTrue(lasting.hasPlusPerks(now: now))
        XCTAssertFalse(lasting.ownsPro())
        XCTAssertFalse(lasting.hasPlusPerks(now: now.addingTimeInterval(2_000)))
        XCTAssertFalse(LedgerProduct.sold.contains(.proYearly))
        XCTAssertFalse(PurchaseCatalog.allProductIDs.contains("com.ledger.pro.yearly"))
        XCTAssertEqual(PurchaseCatalog.item(forProductID: "com.ledger.pro.yearly"), .plan(.proYearly))
        XCTAssertEqual(StoredEntitlements(lasting, verifiedAt: now).snapshot.owned, [.proYearly])
    }

    func testPlusRemovesAdsAndFounderAndProDoNotNeedItForTheirOwnPerks() {
        let plus = EntitlementSnapshot(owned: [.plusYearly], plusExpires: now.addingTimeInterval(1_000))
        XCTAssertTrue(plus.isAdFree(now: now))
        XCTAssertTrue(plus.isPlus(now: now))
        XCTAssertFalse(plus.ownsPro())
        XCTAssertFalse(EntitlementSnapshot.free.isAdFree(now: now))
    }

    func testEveryPlanProductIsPricedAndTheNewOnesAreInTheTable() {
        XCTAssertEqual(GoldPrices.planCents(LedgerProduct.plusMonthly.rawValue), 499)
        XCTAssertEqual(GoldPrices.planCents(LedgerProduct.plusYearly.rawValue), 3_999)
        XCTAssertEqual(GoldPrices.planCents(LedgerProduct.pro.rawValue), 9_999)
        XCTAssertEqual(GoldPrices.planCents(LedgerProduct.founder.rawValue), 19_999)
        XCTAssertEqual(GoldPrices.starterPackCents, 99)
        XCTAssertEqual(GoldPrices.starterPackGold, 30)
        XCTAssertEqual(GoldPrices.plusMonthlyGold, 60)
        XCTAssertEqual(GoldPrices.plusGoldDays, 30)
        XCTAssertGreaterThan(GoldStore.seasonLevels.priceCents, GoldStore.seasonBundle.priceCents)
        XCTAssertGreaterThan(GoldStore.seasonLevels.tiers, 0)
        XCTAssertEqual(GoldStore.seasonBundle.tiers, 0)
        XCTAssertTrue(GoldStore.seasonLevels.includesPlus)
        XCTAssertEqual(PurchaseCatalog.seasonLevelsID, "com.ledger.season.levels")
        XCTAssertNotEqual(PurchaseCatalog.seasonLevelsID, PurchaseCatalog.seasonBundleID)
    }

    func testTheProBundleIsAboutTenStandardBoxesAndFounderIsTheBiggestGold() {
        XCTAssertEqual(GoldPrices.founderBundleGold, 2_500)
        XCTAssertEqual(GoldPrices.proBundleGold, 20 * BoxKind.cabinet.price)
        XCTAssertGreaterThan(GoldPrices.founderBundleGold, GoldPrices.proBundleGold)
        let biggestPack: Int = GoldStore.packs.map { $0.gold }.max() ?? 0
        XCTAssertGreaterThan(GoldPrices.proBundleGold, biggestPack / 4)
        XCTAssertEqual(PurchaseCatalog.goldGranted(.perk(.pro), firstPurchase: true), GoldPrices.proBundleGold)
        XCTAssertEqual(PurchaseCatalog.goldGranted(.perk(.founder), firstPurchase: false), GoldPrices.founderBundleGold)
        XCTAssertEqual(PurchaseCatalog.goldGranted(.perk(.founderPass), firstPurchase: true), 0)
        XCTAssertEqual(PurchaseCatalog.goldGranted(.plan(.founder), firstPurchase: true), 0)
        XCTAssertEqual(PurchaseCatalog.goldGranted(.seasonLevels, firstPurchase: true), GoldStore.seasonLevels.gold)
    }

    func testBothProProductsShareOneGoldClaimSoSwitchingNeverPaysTwice() {
        XCTAssertEqual(PlanPerk.perk(for: .pro), .pro)
        XCTAssertNil(PlanPerk.perk(for: .proYearly))
        XCTAssertEqual(PlanPerk.perk(for: .founder), .founder)
        XCTAssertNil(PlanPerk.perk(for: .plusMonthly))
        XCTAssertNil(PlanPerk.perk(for: .plusYearly))
        XCTAssertEqual(PlanPerk.pro.claimID(season: 1), PlanPerk.pro.claimID(season: 7))
        XCTAssertNotEqual(PlanPerk.founderPass.claimID(season: 1), PlanPerk.founderPass.claimID(season: 2))
        var ledger = DeliveryLedger()
        let id: String = PlanPerk.pro.claimID(season: 1)
        XCTAssertTrue(ledger.record(PurchaseDelivery(transactionID: id, productID: PurchaseCatalog.productID(.perk(.pro)), gold: GoldPrices.proBundleGold)))
        XCTAssertFalse(ledger.record(PurchaseDelivery(transactionID: id, productID: PurchaseCatalog.productID(.perk(.pro)), gold: GoldPrices.proBundleGold)))
    }

    func testPerksAreNeverStoreProducts() {
        for k in PlanPerk.allCases {
            let id: String = PurchaseCatalog.productID(.perk(k))
            XCTAssertNil(PurchaseCatalog.item(forProductID: id), id)
            XCTAssertFalse(PurchaseCatalog.allProductIDs.contains(id), id)
        }
    }

    func testFounderIsSoldOnlyInSeasonOne() {
        XCTAssertEqual(GoldPrices.founderLastSeason, 1)
        XCTAssertTrue(PlanPerks.founderOnSale(season: 1))
        XCTAssertFalse(PlanPerks.founderOnSale(season: 2))
        XCTAssertTrue(PlanPerks.founderPassOpen(season: 1))
        XCTAssertFalse(PlanPerks.founderPassOpen(season: 2))
        XCTAssertGreaterThan(GoldPrices.founderPassTiers, 0)
    }

    func testPlanFlairsExistAreBoundAndNeverSoldOrDropped() throws {
        for id in [PlanPerks.plusFlair, PlanPerks.founderFlair] {
            let c: GoldCosmetic = try XCTUnwrap(GoldCosmetics.cosmetic(id), id)
            XCTAssertEqual(c.source, .plan, id)
            XCTAssertEqual(c.item.kind, .richListFlair, id)
            XCTAssertTrue(c.item.accountBound, id)
            XCTAssertNil(c.price, id)
            XCTAssertTrue(TradeRules.isAccountBound(id), id)
            XCTAssertNotNil(SeasonRewards.item(id), id)
            for r in BoxRarity.allCases { XCTAssertFalse(GoldCosmetics.boxPool(r, owned: []).contains { $0.id == id }, id) }
            XCTAssertFalse(GoldCosmetics.storeItems.contains { $0.id == id }, id)
        }
        XCTAssertEqual(PlanPerks.cosmetics(for: .plusYearly), [PlanPerks.plusFlair])
        XCTAssertEqual(PlanPerks.cosmetics(for: .plusMonthly), [PlanPerks.plusFlair])
        XCTAssertEqual(PlanPerks.cosmetics(for: .founder), [PlanPerks.founderFlair, PlanPerks.plusFlair])
        XCTAssertEqual(PlanPerks.cosmetics(for: .pro), [PlanPerks.plusFlair])
        var pass = SeasonPass(today: SeasonCatalog.today())
        pass.grantOwned(PlanPerks.plusFlair)
        XCTAssertTrue(pass.owned.contains(PlanPerks.plusFlair))
    }

    func testEachPlanHasItsProfileIconAndFounderHasAPack() throws {
        let list: [JSONValue] = try avatars()
        func unlock(_ id: String) -> String? { list.first { $0["id"].string == id }?["unlock"].string }
        XCTAssertEqual(unlock(PlanPerks.plusAvatar), "plus")
        XCTAssertEqual(list.first { $0["id"].string == PlanPerks.plusAvatar }?["tier"].string, "common")
        XCTAssertEqual(unlock(PlanPerks.proAvatar), "proOwner")
        let founder: [JSONValue] = list.filter { $0["unlock"].string == "founder" }
        XCTAssertGreaterThanOrEqual(founder.count, 3)
        for a in founder + list.filter { [PlanPerks.plusAvatar, PlanPerks.proAvatar].contains($0["id"].string) } {
            XCTAssertTrue(a["bound"].bool, "\(a["id"].string) cannot be traded")
        }
        for a in founder { XCTAssertTrue(a["founderEdition"].bool, a["id"].string) }
    }

    func testFounderLogosAreLockedUntilFounderAndUnlockedAfter() {
        let logos: [LogoCatalogue.Logo] = LogoCatalogue.all.filter { $0.source == .plan(PlanPerks.founderLogoPerk) }
        XCTAssertGreaterThanOrEqual(logos.count, 3)
        let none: Set<String> = PlanPerks.perks(owned: [.pro, .plusYearly])
        let founder: Set<String> = PlanPerks.perks(owned: [.founder])
        XCTAssertTrue(none.isEmpty)
        for l in logos {
            XCTAssertFalse(LogoCatalogue.isUnlocked(l, level: 100, ladderOn: false, owned: [l.id], perks: none), l.id)
            XCTAssertTrue(LogoCatalogue.isUnlocked(l, level: 1, ladderOn: true, owned: [], perks: founder), l.id)
            XCTAssertEqual(LogoCatalogue.how(l), "Founder's Edition")
        }
    }
}
