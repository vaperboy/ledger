import XCTest
import GameCore
@testable import Simulation

final class GoldBoxesTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    func testOddsAddUpAndEveryBoxIsFair() {
        for kind in BoxKind.allCases {
            XCTAssertEqual(BoxOdds.rows(kind).reduce(0) { $0 + $1.weight }, BoxOdds.totalWeight, "\(kind) weights")
            XCTAssertEqual(BoxOdds.rarityPercent(kind).reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001)
            XCTAssertTrue(BoxOdds.isFair(kind), "\(kind) must return less gold than it costs")
        }
    }

    func testPaidBoxAverageGoldIsBelowPriceAndNoPrizeReachesIt() {
        for kind in BoxKind.allCases where kind.isPaid {
            XCTAssertLessThan(BoxOdds.expectedGold(kind), Double(kind.price))
            XCTAssertLessThan(BoxOdds.largestGold(kind), kind.price)
            XCTAssertLessThan(BoxOdds.expectedGold(kind), Double(kind.price) / 10)
        }
    }

    func testFairnessCheckCatchesAGenerousBox() {
        XCTAssertGreaterThan(BoxOdds.expectedGold(.cabinet), 1)
        XCTAssertFalse(BoxOdds.expectedGold(.cabinet) < 1)
    }

    func testFreeBoxGoldIsSmallAndDoublingIsRare() {
        XCTAssertEqual(BoxOdds.doubleGoldChance, 100, "1 in 100")
        XCTAssertLessThanOrEqual(BoxOdds.largestGold(.free), 50)
        var doubled = 0, gold = 0
        for n in 0..<20_000 {
            let r = BoxOdds.open(.free, pity: BoxPity(), ownedCosmetics: [], seed: "f\(n)").result
            if case .gold(_, let d) = r.content { gold += 1; if d { doubled += 1 } }
        }
        XCTAssertGreaterThan(gold, 5_000)
        let share = Double(doubled) / Double(gold)
        XCTAssertGreaterThan(share, 0.003); XCTAssertLessThan(share, 0.025)
    }

    func testPaidBoxesNeverDoubleGold() {
        for n in 0..<3_000 {
            if case .gold(let g, let d) = BoxOdds.open(.cabinet, pity: BoxPity(), ownedCosmetics: [], seed: "c\(n)").result.content {
                XCTAssertFalse(d); XCTAssertLessThan(g, BoxKind.cabinet.price)
            }
        }
    }

    func testRarityFrequenciesMatchTheTable() {
        var counts: [BoxRarity: Int] = [:]
        let n = 30_000
        for i in 0..<n {
            let r = BoxOdds.open(.cabinet, pity: BoxPity(), ownedCosmetics: [], seed: "t\(i)").result
            if !r.guaranteed { counts[r.rarity, default: 0] += 1 }
        }
        for (rarity, percent) in BoxOdds.rarityPercent(.cabinet) {
            let seen = Double(counts[rarity] ?? 0) / Double(n) * 100
            XCTAssertEqual(seen, percent, accuracy: max(1.0, percent * 0.25), "\(rarity)")
        }
    }

    func testGuaranteeAfterTenPaidBoxesWithoutARare() {
        var pity = BoxPity()
        XCTAssertFalse(pity.nextIsGuaranteed)
        for _ in 0..<(BoxPity.threshold - 1) { pity.record(.common) }
        XCTAssertTrue(pity.nextIsGuaranteed)
        XCTAssertTrue(pity.text.contains("guaranteed"))
        for n in 0..<500 {
            let out = BoxOdds.open(.cabinet, pity: pity, ownedCosmetics: [], seed: "p\(n)")
            XCTAssertTrue(out.result.guaranteed)
            XCTAssertGreaterThanOrEqual(out.result.rarity, .rare)
            if case .gold = out.result.content { XCTFail("a guaranteed prize is an item") }
            if case .money = out.result.content { XCTFail("a guaranteed prize is an item") }
            XCTAssertEqual(out.pity.sinceRare, 0)
        }
    }

    func testPityCountsPaidBoxesAndResetsOnRare() {
        var p = BoxPity()
        p.record(.common); p.record(.common)
        XCTAssertEqual(p.sinceRare, 2)
        XCTAssertTrue(p.text.contains("8 more"))
        p.record(.epic)
        XCTAssertEqual(p.sinceRare, 0)
        let free = BoxOdds.open(.free, pity: BoxPity(sinceRare: 4), ownedCosmetics: [], seed: "x")
        XCTAssertEqual(free.pity.sinceRare, 4, "free boxes do not move the count")
    }

    func testNoPlayerGoesTenPaidBoxesWithoutARare() {
        var pity = BoxPity()
        var worst = 0
        for n in 0..<4_000 {
            let out = BoxOdds.open(.cabinet, pity: pity, ownedCosmetics: [], seed: "w\(n)")
            pity = out.pity
            worst = max(worst, pity.sinceRare)
        }
        XCTAssertLessThan(worst, BoxPity.threshold)
    }

    func testOpeningIsRepeatableAndOwnedCosmeticsAreNotOfferedAgain() {
        let a = BoxOdds.open(.grand, pity: BoxPity(), ownedCosmetics: [], seed: "same")
        let b = BoxOdds.open(.grand, pity: BoxPity(), ownedCosmetics: [], seed: "same")
        XCTAssertEqual(a.result, b.result)
        let everything = Set(GoldCosmetics.everything.map(\.id))
        for n in 0..<2_000 {
            if case .cosmetic = BoxOdds.open(.grand, pity: BoxPity(), ownedCosmetics: everything, seed: "o\(n)").result.content { XCTFail("owned cosmetic offered") }
        }
    }

    func testDisclosureListsEveryRow() {
        for kind in BoxKind.allCases {
            XCTAssertEqual(BoxOdds.disclosure(kind).count, BoxOdds.rows(kind).count)
            XCTAssertEqual(BoxOdds.disclosure(kind).reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001)
        }
    }

    func testGoldPacksGiveMoreGoldPerUnitWhenBigger() {
        let per = GoldStore.packs.map(GoldStore.goldPerUnit)
        XCTAssertEqual(per, per.sorted())
        XCTAssertEqual(Set(per).count, per.count, "strictly more per unit")
        XCTAssertEqual(GoldStore.extraPercent(GoldStore.packs[0]), 0)
        XCTAssertGreaterThan(GoldStore.extraPercent(GoldStore.packs.last!), 30)
        let first = GoldStore.packs[1]
        XCTAssertEqual(GoldStore.totalGold(first, firstPurchase: true), first.gold * 2)
        XCTAssertEqual(GoldStore.totalGold(first, firstPurchase: false), first.gold)
        XCTAssertTrue(GoldStore.seasonBundle.includesPlus)
    }

    func testBoxBundlesSave() {
        for b in GoldStore.boxBundles {
            XCTAssertLessThan(b.price, b.singlesPrice)
            XCTAssertGreaterThan(b.savingPercent, 0)
        }
    }

    func testAnEliteTierIsTheDearestOfItsFamilyWithTheBestOdds() {
        func share(_ k: BoxKind, _ r: BoxRarity) -> Double { BoxOdds.rarityPercent(k).first { $0.rarity == r }?.percent ?? 0 }
        func epicUp(_ k: BoxKind) -> Double { share(k, .epic) + share(k, .legendary) }
        let families: [[BoxKind]] = [[.cabinet, .grand, .elite], [.cardBasic, .cardPremium, .cardElite], [.eventBasic, .eventPremium, .eventElite]]
        XCTAssertEqual(Set(families.flatMap { $0 }), Set(BoxKind.allCases.filter { $0.isPaid }), "every paid box sits in one family")
        for f in families {
            XCTAssertEqual(f.map(\.price), f.map(\.price).sorted(), "\(f)")
            XCTAssertEqual(Set(f.map(\.price)).count, f.count, "\(f): three different prices")
            XCTAssertLessThan(epicUp(f[0]), epicUp(f[1]), "\(f)")
            XCTAssertLessThan(epicUp(f[1]), epicUp(f[2]), "\(f)")
            XCTAssertLessThan(share(f[1], .legendary), share(f[2], .legendary), "\(f)")
        }
        for (usual, event) in zip(families[0], families[2]) {
            XCTAssertGreaterThan(event.price, usual.price, "\(event)")
            XCTAssertGreaterThanOrEqual(epicUp(event), epicUp(usual), "\(event)")
        }
        XCTAssertTrue(BoxKind.allCases.allSatisfy { $0.price <= BoxKind.eventElite.price }, "the Elite event box is the dearest box")
        XCTAssertGreaterThanOrEqual(share(.eventElite, .legendary), share(.elite, .legendary))
        let elite: BoxBundle? = GoldStore.boxBundles.first { $0.kind == .elite }
        XCTAssertNotNil(elite)
        XCTAssertTrue(GoldStore.boxBundles.allSatisfy { $0.kind == .elite || $0.price < (elite?.price ?? 0) })
        XCTAssertTrue(GoldStore.boxBundles.allSatisfy { !$0.kind.isEvent }, "event boxes are sold one at a time")
    }

    func testCashSitsBelowTheRarestRows() {
        for kind in BoxKind.allCases {
            for row in BoxOdds.rows(kind) where row.rarity >= .epic {
                switch row.prize {
                case .gold, .money: XCTFail("\(kind) pays cash or gold at \(row.rarity)")
                default: break
                }
            }
            if let top = BoxOdds.rows(kind).last, !kind.isCardPack {
                XCTAssertEqual(top.prize, .cosmetic, "\(kind): the rarest row is a cosmetic")
            }
        }
    }

    func testEventBoxesDropOnlyTheirOwnExclusivesAtEpicAndAbove() {
        XCTAssertGreaterThanOrEqual(EventBoxes.sets.count, 12)
        XCTAssertEqual(BoxKind.events, [.eventBasic, .eventPremium, .eventElite])
        var all: Set<String> = []
        func items(_ b: EventBox, _ r: BoxRarity) -> Set<String> { Set(EventBoxes.cosmetics.filter { b.items.contains($0.id) && $0.rarity == r }.map(\.id)) }
        for s in EventBoxes.sets {
            XCTAssertEqual(s.boxes.map(\.tier), [.basic, .premium, .elite], s.id)
            let skins: Int = EventBoxes.cosmetics.filter { s.items.contains($0.id) && ($0.item.kind == .bankCard || $0.item.kind == .screenBackground) }.count
            XCTAssertEqual(s.items.count, 18 + skins, s.id)
            for id in s.items { XCTAssertTrue(all.insert(id).inserted, "\(id) is in two events") }
            guard s.boxes.count == 3 else { continue }
            let basic: EventBox = s.boxes[0], premium: EventBox = s.boxes[1], elite: EventBox = s.boxes[2]
            for b in s.boxes {
                XCTAssertEqual(Set(b.items).count, b.items.count, b.id)
                XCTAssertTrue(Set(b.items).isSubset(of: Set(s.items)), "\(b.id) drops an item of another event")
            }
            XCTAssertEqual(Set(elite.items), Set(s.items), "\(s.id): the Elite box drops everything")
            XCTAssertEqual(items(elite, .epic).count, 12 + skins, s.id)
            XCTAssertEqual(items(elite, .legendary).count, 6, s.id)
            XCTAssertTrue(items(basic, .legendary).isEmpty, "\(s.id): no legendary in the Basic box")
            XCTAssertTrue((2...6).contains(items(basic, .epic).count), s.id)
            XCTAssertTrue(Set(basic.items).isSubset(of: Set(premium.items)), s.id)
            XCTAssertGreaterThan(items(premium, .epic).count, items(basic, .epic).count, s.id)
            XCTAssertLessThan(items(premium, .epic).count, 12 + skins, s.id)
            XCTAssertTrue((1...5).contains(items(premium, .legendary).count), s.id)
        }
        XCTAssertEqual(all.count, 219)
        XCTAssertEqual(Set(EventBoxes.cosmetics.map(\.id)), all)
        XCTAssertTrue(EventBoxes.cosmetics.allSatisfy { $0.rarity >= .epic && $0.source == .event })
        XCTAssertFalse(BoxOdds.rows(.eventBasic).contains { $0.rarity == .legendary })
        for r in BoxRarity.allCases { XCTAssertTrue(GoldCosmetics.boxPool(r, owned: []).allSatisfy { !all.contains($0.id) }) }
        XCTAssertTrue(StoreRotation.eligible().allSatisfy { !all.contains($0.id) })
        XCTAssertTrue(SeasonRewards.everything.allSatisfy { !all.contains($0.id) })
        let day: Int = EventBoxes.epochDay + 3
        XCTAssertEqual(EventBoxes.current(day: day).map(\.id), EventBoxes.current(day: day + 10).map(\.id))
        XCTAssertNotEqual(EventBoxes.current(day: day).map(\.id), EventBoxes.current(day: day + EventBoxes.rotationDays).map(\.id))
        XCTAssertEqual(EventBoxes.current(day: day).count, 3)
        XCTAssertEqual(EventBoxes.currentSet(day: day)?.id, EventBoxes.sets.first?.id)
        for kind in BoxKind.events {
            let mine: Set<String> = Set(EventBoxes.box(kind)?.items ?? [])
            XCTAssertFalse(mine.isEmpty, "\(kind)")
            var exclusives = 0
            for n in 0..<400 {
                let r = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "ev\(kind.rawValue)\(n)").result
                guard case .cosmetic(let id) = r.content else { continue }
                if r.rarity >= .epic { XCTAssertTrue(mine.contains(id), id); exclusives += 1 } else { XCTAssertFalse(all.contains(id), id) }
            }
            XCTAssertGreaterThan(exclusives, 0, "\(kind) gave none of its exclusives")
        }
    }

    func testRetiredEventBoxesReadAsThePremiumEventBox() throws {
        for old in ["event1", "event2", "event3", "event4", "event5", "event6"] {
            XCTAssertEqual(BoxKind(stored: old), .eventPremium)
            XCTAssertNil(BoxKind(rawValue: old))
        }
        XCTAssertEqual(BoxKind(stored: "elite"), .elite)
        XCTAssertNil(BoxKind(stored: "nonsense"))
        let decoded: [BoxKind] = try JSONDecoder().decode([BoxKind].self, from: Data("[\"event4\",\"cabinet\",\"eventElite\"]".utf8))
        XCTAssertEqual(decoded, [.eventPremium, .cabinet, .eventElite])
        XCTAssertThrowsError(try JSONDecoder().decode([BoxKind].self, from: Data("[\"nonsense\"]".utf8)))
        XCTAssertEqual(String(decoding: try JSONEncoder().encode([BoxKind.eventBasic]), as: UTF8.self), "[\"eventBasic\"]")
        XCTAssertEqual(BoxKind.currentStock(["event1": 2, "event6": 1, "eventPremium": 1, "cabinet": 3]), ["eventPremium": 4, "cabinet": 3])
    }

    func testStoreAccess() {
        XCTAssertEqual(StoreAccess.access(adultConfirmed: nil, countryCode: "NO"), .hidden, "no confirmation hides the store")
        XCTAssertEqual(StoreAccess.access(adultConfirmed: false, countryCode: "NO"), .hidden)
        XCTAssertEqual(StoreAccess.access(adultConfirmed: true, countryCode: "NO"), .open(paidBoxes: true))
        XCTAssertEqual(StoreAccess.paidBoxRestrictedCountries, ["BE", "NL"])
        XCTAssertEqual(StoreAccess.access(adultConfirmed: true, countryCode: "NL"), .open(paidBoxes: false))
        XCTAssertEqual(StoreAccess.access(adultConfirmed: true, countryCode: "be", restricted: ["BE", "NL"]), .open(paidBoxes: false))
        XCTAssertEqual(StoreAccess.access(adultConfirmed: true, countryCode: "uk", restricted: ["UK"]), .open(paidBoxes: false))
        XCTAssertEqual(StoreAccess.access(adultConfirmed: true, countryCode: nil, restricted: ["BE"]), .open(paidBoxes: true))
    }

    func testSeasonPassGrantsBoxesAndGoldWithoutBreakingTheTable() {
        let boxes = SeasonRewards.all.filter { $0.kind == .box }
        let gold = SeasonRewards.all.filter { $0.kind == .gold }
        XCTAssertFalse(boxes.isEmpty); XCTAssertFalse(gold.isEmpty)
        XCTAssertTrue(gold.allSatisfy { $0.amount > 0 && $0.amount <= 70 }, "a little gold")
        XCTAssertTrue((boxes + gold).allSatisfy { !$0.kind.isEquippable })
        var p = SeasonPass(today: SeasonCatalog.today())
        p.earned = SeasonPass.maxXP
        let got = p.claimAll(isPlus: true)
        let seasonBoxes = (p.seasonDef?.rewards ?? []).filter { $0.kind == .box }
        XCTAssertFalse(seasonBoxes.isEmpty)
        XCTAssertEqual(got.filter { $0.kind == .box }.reduce(0) { $0 + $1.amount }, seasonBoxes.reduce(0) { $0 + $1.amount })
    }

    func testBoughtCosmeticsEquip() {
        var p = SeasonPass(today: SeasonCatalog.today())
        p.grantOwned("gold.backdrop.fog")
        XCTAssertEqual(p.equipped["backdrop"], "gold.backdrop.fog")
        p.grantOwned("gold.backdrop.slate")
        XCTAssertEqual(p.equipped["backdrop"], "gold.backdrop.fog", "the first is kept")
        p.equip("gold.backdrop.slate")
        XCTAssertEqual(p.equipped["backdrop"], "gold.backdrop.slate")
        p.grantOwned("nonsense")
        XCTAssertFalse(p.owned.contains("nonsense"))
    }

    func testPaidBoxesAlsoHoldCashInTheRareTiers() {
        for kind in BoxKind.cardPacks { XCTAssertEqual(BoxOdds.moneyPercent(kind), 0, "\(kind): a card pack holds cards only") }
        for kind in BoxKind.standard where kind.isPaid {
            XCTAssertGreaterThan(BoxOdds.moneyPercent(kind), 0)
            XCTAssertLessThanOrEqual(BoxOdds.moneyPercent(kind), 5)
            var cash = 0
            for n in 0..<20_000 {
                let r = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "m\(n)").result
                if case .money(let m) = r.content {
                    cash += 1
                    XCTAssertGreaterThanOrEqual(r.rarity, .rare)
                    XCTAssertLessThanOrEqual(m, BoxOdds.moneyCap)
                }
            }
            XCTAssertGreaterThan(cash, 20, "\(kind) pays cash now and then")
        }
    }

    func testOpeningTenIsRepeatableTracksPityAndNeverRepeatsACosmetic() {
        let a = BoxOdds.openMany(.grand, count: 10, pity: BoxPity(), ownedCosmetics: [], seed: "ten")
        let b = BoxOdds.openMany(.grand, count: 10, pity: BoxPity(), ownedCosmetics: [], seed: "ten")
        XCTAssertEqual(a.results, b.results)
        XCTAssertEqual(a.results.count, 10)
        XCTAssertLessThan(a.pity.sinceRare, BoxPity.threshold)
        XCTAssertTrue(a.results.contains { $0.rarity >= .rare }, "ten paid boxes always hold a rare or better")
        XCTAssertTrue(BoxOdds.openMany(.free, count: 0, pity: BoxPity(), ownedCosmetics: [], seed: "none").results.isEmpty)
        for n in 0..<200 {
            let out = BoxOdds.openMany(.grand, count: 10, pity: BoxPity(), ownedCosmetics: [], seed: "u\(n)")
            let ids: [String] = out.results.compactMap { r in if case .cosmetic(let id) = r.content { return id } else { return nil } }
            XCTAssertEqual(Set(ids).count, ids.count, "a cosmetic won in the batch is not offered again in it")
        }
    }

    func testTheHaulAddsUpWhatTenBoxesHeld() {
        let rs: [BoxResult] = [
            BoxResult(rarity: .common, content: .gold(20, doubled: false), guaranteed: false),
            BoxResult(rarity: .rare, content: .gold(40, doubled: false), guaranteed: false),
            BoxResult(rarity: .rare, content: .money(1_000), guaranteed: false),
            BoxResult(rarity: .epic, content: .money(2_000), guaranteed: false),
            BoxResult(rarity: .common, content: .cosmetic("gold.backdrop.fog"), guaranteed: false),
            BoxResult(rarity: .common, content: .artifact(ArtifactItem(defID: "abacus", serial: 3)), guaranteed: false)
        ]
        let h = BoxHaul(rs)
        XCTAssertEqual(h.gold, 60)
        XCTAssertEqual(h.money, 3_000)
        XCTAssertEqual(h.cosmetics, ["gold.backdrop.fog"])
        XCTAssertEqual(h.artifacts.map(\.id), ["abacus#3"])
    }

    func testTheWalletSaysWhenGoldRunsShortAndWhichPackClosesTheGap() throws {
        let w = GoldWallet(balance: 15)
        XCTAssertNil(GoldWallet(balance: BoxKind.cabinet.price).shortfall(for: BoxKind.cabinet.price, purpose: .box), "the box price is there")
        let short = try XCTUnwrap(w.shortfall(for: 35, purpose: .box))
        XCTAssertEqual(short.available, 15)
        XCTAssertEqual(short.missing, 20)
        XCTAssertTrue(short.text.contains("20 gold short"))
        XCTAssertEqual(short.suggestedPack(firstPurchase: false)?.id, GoldStore.packs[0].id)
        let big = try XCTUnwrap(GoldWallet(balance: 0).shortfall(for: 380, purpose: .cosmetic))
        let pack = try XCTUnwrap(big.suggestedPack(firstPurchase: false))
        XCTAssertGreaterThanOrEqual(pack.gold, 380)
        XCTAssertNotNil(big.suggestedPack(firstPurchase: true))
        XCTAssertLessThanOrEqual(try XCTUnwrap(big.suggestedPack(firstPurchase: true)).priceCents, pack.priceCents, "the bonus can only make a smaller pack enough")
        XCTAssertNil(GoldWallet(balance: 0).shortfall(for: 1_000_000, purpose: .box)?.suggestedPack(firstPurchase: true), "no pack covers a huge gap")
    }

    func testEliteBoxesNeverGiveCommon() {
        for kind in [BoxKind.elite, .cardElite, .eventElite] {
            let common: Double = BoxOdds.rarityPercent(kind).first { $0.rarity == .common }?.percent ?? 0
            XCTAssertEqual(common, 0, accuracy: 0.0001, "\(kind)")
        }
    }

    func testEliteBoxesStillGiveItemsAtTheStatedRate() {
        let rows: [BoxRow] = BoxOdds.rows(.elite)
        let total: Double = Double(rows.reduce(0) { (sum: Int, r: BoxRow) -> Int in sum + r.weight })
        let items: Double = Double(rows.filter { (r: BoxRow) -> Bool in
            switch r.prize {
            case .cosmetic, .artifact: return true
            default: return false
            }
        }.reduce(0) { (sum: Int, r: BoxRow) -> Int in sum + r.weight })
        XCTAssertEqual(items / total, 0.91, accuracy: 0.0001)
        XCTAssertEqual(BoxOdds.moneyPercent(.elite), 2.0, accuracy: 0.0001)
    }

    func testTheStoreSellsNoSaveSlot() {
        XCTAssertFalse(GoldCosmetics.everything.contains { $0.id.hasPrefix("gold.slot") || $0.item.title.lowercased().contains("save slot") })
        XCTAssertNil(GoldPrices.item("gold.slot.1"))
        XCTAssertFalse(GoldCosmetics.storeItems.contains { $0.id.hasPrefix("gold.slot") })
    }
}
