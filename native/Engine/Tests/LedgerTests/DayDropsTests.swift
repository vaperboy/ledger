import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class DayDropsTests: XCTestCase {
    private let rolls = 20_000

    private func world(_ seed: Int, trade: String = "cafe") throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, .me, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 300_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
        }
        guard id != 0 else { throw SetupFailure("no company") }
        e.ensureDayCard()
        return (e, id)
    }

    private func playDay(_ e: inout GameEngine, option: Int = 0) throws -> DayLoopResult {
        if let card = e.dayCard { e.answerDecision(messageID: card.id, option: min(option, card.options.count - 1)) }
        e.nextDay()
        return try XCTUnwrap(e.dayResult)
    }

    private func playDays(_ e: inout GameEngine, _ n: Int) throws -> [DayLoopResult] {
        var out: [DayLoopResult] = []
        for _ in 0..<n { out.append(try playDay(&e)) }
        return out
    }

    private func setOffer(_ e: inout GameEngine, _ o: DayOffer) {
        e.update { s, _, _ in DayLoop.edit(&s) { $0["offer"] = DayOffers.json(o) } }
    }

    private func frequency<T: Hashable>(_ values: [T]) -> [T: Double] {
        var counts: [T: Int] = [:]
        for v in values { counts[v, default: 0] += 1 }
        return counts.mapValues { Double($0) / Double(values.count) }
    }

    func testTheOddsAddUpAndBetterDaysDropMoreAndBetterBoxes() {
        var last: [DayDropKind: Double] = [:]
        for q in stride(from: 0.0, through: 1.0, by: 0.1) {
            let odds = DayDrops.odds(quality: q)
            XCTAssertEqual(odds.reduce(0) { $0 + $1.probability }, 1, accuracy: 1e-9)
            XCTAssertEqual(Set(odds.map { $0.kind }), Set(DayDropKind.allCases))
            let now = Dictionary(uniqueKeysWithValues: odds.map { ($0.kind, $0.probability) })
            if !last.isEmpty {
                XCTAssertLessThan(now[.nothing]!, last[.nothing]!)
                XCTAssertGreaterThan(now[.box]!, last[.box]!)
                XCTAssertGreaterThan(now[.offer]!, last[.offer]!)
            }
            last = now
            XCTAssertEqual(DayDrops.boxOdds(quality: q).reduce(0) { $0 + $1.probability }, 1, accuracy: 1e-9)
        }
        let low = Dictionary(uniqueKeysWithValues: DayDrops.boxOdds(quality: 0.1).map { ($0.kind, $0.probability) })
        let high = Dictionary(uniqueKeysWithValues: DayDrops.boxOdds(quality: 0.95).map { ($0.kind, $0.probability) })
        XCTAssertGreaterThan(low[.free]!, high[.free]!)
        XCTAssertNil(low[.elite])
        XCTAssertGreaterThan(high[.elite] ?? 0, 0)
        XCTAssertGreaterThan(high[.grand]!, low[.grand] ?? 0)
        XCTAssertEqual(DayDrops.odds(quality: -3).map { $0.probability }, DayDrops.odds(quality: 0).map { $0.probability })
        XCTAssertEqual(DayDrops.odds(quality: 9).map { $0.probability }, DayDrops.odds(quality: 1).map { $0.probability })
    }

    func testTheBoxRarityRisesStepByStepWithTheBands() {
        var rarity: [Double] = []
        for q in [0.1, 0.5, 0.8, 0.95] {
            let odds = DayDrops.boxOdds(quality: q)
            rarity.append(odds.filter { $0.kind != .free && $0.kind != .cabinet }.reduce(0) { $0 + $1.probability })
        }
        XCTAssertEqual(rarity, rarity.sorted())
        XCTAssertEqual(Set(rarity).count, 4)
    }

    func testRolledKindsFollowTheOddsAtEveryQuality() {
        for q in [0.0, 0.5, 1.0] {
            var seen: [DayDropKind] = []
            for i in 0..<rolls {
                var r = HashedRandom("kinds:\(q):\(i)")
                seen.append(DayDrops.rollKind(quality: q, &r))
            }
            let freq = frequency(seen)
            for o in DayDrops.odds(quality: q) { XCTAssertEqual(freq[o.kind] ?? 0, o.probability, accuracy: 0.02, "q \(q) \(o.kind)") }
        }
    }

    func testRolledBoxesFollowTheirBandTable() {
        for q in [0.1, 0.5, 0.8, 0.95] {
            var seen: [BoxKind] = []
            for i in 0..<rolls {
                var r = HashedRandom("boxes:\(q):\(i)")
                seen.append(DayDrops.rollBox(quality: q, &r))
            }
            let freq = frequency(seen)
            for o in DayDrops.boxOdds(quality: q) { XCTAssertEqual(freq[o.kind] ?? 0, o.probability, accuracy: 0.02, "q \(q) \(o.kind)") }
            for k in BoxKind.allCases where !DayDrops.boxOdds(quality: q).contains(where: { $0.kind == k }) { XCTAssertNil(freq[k], "q \(q) \(k)") }
        }
    }

    func testSmallGoldStaysInRangeAndTheJackpotIsRare() {
        var amounts: [Int] = []
        var jackpots = 0
        for i in 0..<rolls {
            var r = HashedRandom("gold:\(i)")
            let g = DayDrops.rollGold(&r)
            if g.jackpot {
                jackpots += 1
                XCTAssertEqual(g.amount, DayDrops.jackpotGold)
            } else {
                amounts.append(g.amount)
                XCTAssertTrue(DayDrops.smallGold.contains(g.amount), "\(g.amount)")
            }
        }
        XCTAssertEqual(Double(jackpots) / Double(rolls), DayDrops.jackpotChance, accuracy: 0.008)
        XCTAssertGreaterThan(jackpots, 0)
        let freq = frequency(amounts)
        for v in DayDrops.smallGold { XCTAssertEqual(freq[v] ?? 0, 1 / Double(DayDrops.smallGold.count), accuracy: 0.03, "\(v)") }
        XCTAssertGreaterThan(DayDrops.jackpotGold, 10 * DayDrops.smallGold.upperBound)
    }

    func testCustomerVisitsAreRareAndBigClientsComeMoreThanInfluencers() {
        var kinds: [DayVisitKind?] = []
        for i in 0..<rolls {
            var r = HashedRandom("visit:\(i)")
            kinds.append(DayDrops.rollVisit(&r))
        }
        let visits = kinds.compactMap { $0 }
        XCTAssertEqual(Double(visits.count) / Double(rolls), DayDrops.visitChance, accuracy: 0.012)
        let freq = frequency(visits)
        XCTAssertEqual(freq[.bigClient] ?? 0, 0.6, accuracy: 0.06)
        XCTAssertEqual(freq[.influencer] ?? 0, 0.4, accuracy: 0.06)
        XCTAssertNil(freq[.press], "the press only comes when booked")
    }

    func testTheSameSeedRollsTheSameDrops() {
        for i in 0..<50 {
            var a = HashedRandom("same:\(i)")
            var b = HashedRandom("same:\(i)")
            XCTAssertEqual(DayDrops.rollKind(quality: 0.6, &a), DayDrops.rollKind(quality: 0.6, &b))
            XCTAssertEqual(DayDrops.rollBox(quality: 0.6, &a), DayDrops.rollBox(quality: 0.6, &b))
            XCTAssertEqual(DayDrops.rollGold(&a).amount, DayDrops.rollGold(&b).amount)
        }
    }

    func testTwoRunsOfTheSameGameDropTheSame() throws {
        var a = try world(31).0
        var b = try world(31).0
        let x = try playDays(&a, 25)
        let y = try playDays(&b, 25)
        XCTAssertEqual(x, y)
    }

    func testATradingDayPaysWithoutAnAnswer() throws {
        var (e, _) = try world(32)
        var traded = 0
        for _ in 0..<40 {
            e.nextDay()
            let r = try XCTUnwrap(e.dayResult)
            XCTAssertFalse(r.played)
            if r.customers > 0 {
                traded += 1
                XCTAssertEqual(r.xp, DayLoop.dayXP)
            }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
        }
        XCTAssertGreaterThan(traded, 20)
        XCTAssertEqual(e.daysPlayed, 0)
    }

    func testAGameWithoutACompanyNeverPlaysADay() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 33)
        for _ in 0..<14 {
            e.nextDay()
            XCTAssertFalse(try XCTUnwrap(e.dayResult).played)
        }
        XCTAssertTrue(e.claimDayDrops().isEmpty)
        XCTAssertEqual(e.daysPlayed, 0)
        XCTAssertNil(e.dayOffer)
    }

    func testATradingDayPaysTheFixedXPAndNoBonusCash() throws {
        var (e, _) = try world(34)
        var results: [DayLoopResult] = []
        for _ in 0..<30 {
            let r: DayLoopResult = try playDay(&e)
            if r.customers > 0 { results.append(r) }
            XCTAssertFalse(e.state.statement.contains { $0.label == "Daily bonus" })
        }
        for r in results { XCTAssertEqual(r.xp, DayLoop.dayXP) }
        XCTAssertGreaterThan(results.count, 20)
    }

    func testDropsAreAppliedToTheWalletOnClaimOnly() throws {
        var (e, _) = try world(35)
        let results = try playDays(&e, 60)
        var boxes: [BoxKind] = []
        var gold = 0
        for r in results {
            for d in r.drops {
                switch d {
                case .box(let b): boxes.append(b)
                case .gold(let n, _): gold += n
                default: break
                }
            }
        }
        XCTAssertFalse(boxes.isEmpty)
        XCTAssertGreaterThan(gold, 0)
        let claim = e.claimDayDrops()
        XCTAssertEqual(claim.gold, gold)
        XCTAssertEqual(claim.boxes.count, boxes.count)
        XCTAssertEqual(Dictionary(grouping: claim.boxes, by: { $0 }).mapValues { $0.count }, Dictionary(grouping: boxes, by: { $0 }).mapValues { $0.count })
        XCTAssertFalse(claim.isEmpty)
        let again = e.claimDayDrops()
        XCTAssertTrue(again.isEmpty)
    }

    func testAnOnlineGameRollsNoGoldOrBoxesBecauseTheServerCannotPayThem() throws {
        func drops(paid: Bool) throws -> (gold: Int, boxes: Int, claim: DayClaim) {
            var (e, _) = try world(35)
            e.setDropRewardsPaid(paid)
            var gold = 0, boxes = 0
            for r in try playDays(&e, 60) {
                for d in r.drops {
                    switch d {
                    case .box: boxes += 1
                    case .gold(let n, _): gold += n
                    default: break
                    }
                }
            }
            return (gold, boxes, e.claimDayDrops())
        }
        let offline = try drops(paid: true)
        XCTAssertGreaterThan(offline.gold + offline.boxes, 0)
        let online = try drops(paid: false)
        XCTAssertEqual(online.gold, 0)
        XCTAssertEqual(online.boxes, 0)
        XCTAssertTrue(online.claim.isEmpty)
    }

    func testTheDropTableMixesWhatTheDesignNamesOverManyDays() throws {
        var kinds: Set<String> = []
        for seed in 36..<40 {
            var (e, _) = try world(seed)
            for _ in 0..<80 {
                let r = try playDay(&e)
                if e.dayOffer != nil { e.answerDayOffer(take: false) }
                for d in r.drops {
                    switch d {
                    case .box: kinds.insert("box")
                    case .gold(_, let jackpot): kinds.insert(jackpot ? "jackpot" : "gold")
                    case .customer: kinds.insert("customer")
                    case .offer(let o): kinds.insert("offer.\(o.kind.rawValue)")
                    }
                }
            }
        }
        for k in ["box", "gold", "customer", "offer.bulkOrder", "offer.pressStory"] { XCTAssertTrue(kinds.contains(k), "\(k) in \(kinds.sorted())") }
    }

    func testARareCustomerSpikesTheDay() throws {
        var visits = 0
        var spiked = 0
        for seed in 41..<47 {
            var (e, _) = try world(seed)
            for r in try playDays(&e, 120) {
                guard let v = r.visit, v.kind != .press else { continue }
                visits += 1
                XCTAssertGreaterThanOrEqual(v.customers, 0)
                XCTAssertGreaterThanOrEqual(r.customers, v.customers)
                XCTAssertTrue(v.line.hasPrefix(v.kind.title + ": "), v.line)
                if v.customers > 0 && v.money > 0 {
                    spiked += 1
                    XCTAssertTrue(v.line.hasPrefix(v.kind.title + ": +"), v.line)
                }
            }
        }
        XCTAssertGreaterThan(visits, 10)
        XCTAssertGreaterThanOrEqual(Double(spiked) / Double(visits), 0.8)
    }

    func testBulkOrderTakenAddsItsGainToTheCompany() throws {
        var (e, id) = try world(50)
        setOffer(&e, DayOffer(kind: .bulkOrder, companyID: id, title: "t", detail: "d", revenue: 900, cost: 400, fee: 0, saving: 0))
        XCTAssertEqual(e.dayOffer?.gain, 500)
        let before = try XCTUnwrap(e.state.company(id)).cash
        let line = e.answerDayOffer(take: true)
        XCTAssertNotNil(line)
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).cash - before, 500, accuracy: 0.01)
        XCTAssertNil(e.dayOffer)
    }

    func testCheapLeaseTakenCutsTheRentAndChargesTheFee() throws {
        var (e, id) = try world(51)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("prem", .object(["owned": .bool(false), "m2": 40, "rent": 520]))
        }
        XCTAssertTrue(DayOffers.rented(try XCTUnwrap(e.state.company(id))))
        setOffer(&e, DayOffer(kind: .cheapLease, companyID: id, title: "t", detail: "d", revenue: 0, cost: 0, fee: 50, saving: 300))
        XCTAssertEqual(e.dayOffer?.gain, 250)
        let before = try XCTUnwrap(e.state.company(id)).cash
        XCTAssertNotNil(e.answerDayOffer(take: true))
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(before - co.cash, 50, accuracy: 0.01)
        XCTAssertEqual(co.value("flags")["rent27"]["m"].double, 1 - DayOffers.leaseCut, accuracy: 1e-9)
        XCTAssertEqual(co.value("flags")["rent27"]["until"].int, e.state.week + DayOffers.leaseWeeks)
        XCTAssertNil(e.dayOffer)
    }

    func testAPressStoryBringsMoreCustomersOnTheNextPlayedDay() throws {
        var (e, id) = try world(52)
        var plain = e
        setOffer(&e, DayOffer(kind: .pressStory, companyID: id, title: "t", detail: "d", revenue: 0, cost: 0, fee: 20, saving: 0))
        let before = try XCTUnwrap(e.state.company(id)).cash
        XCTAssertNotNil(e.answerDayOffer(take: true))
        XCTAssertEqual(DayLoop.pending(e.state)[id]?.press, true)
        XCTAssertEqual(before - (try XCTUnwrap(e.state.company(id)).cash), 20, accuracy: 0.01)
        let withPress = try playDay(&e)
        let without = try playDay(&plain)
        XCTAssertEqual(withPress.visit?.kind, .press)
        XCTAssertGreaterThan(withPress.customers, without.customers)
        XCTAssertNotEqual(DayLoop.pending(e.state)[id]?.press, true, "the story runs once")
    }

    func testAPressStoryAloneDoesNotCountAsAPlayedMove() throws {
        var (e, id) = try world(53)
        setOffer(&e, DayOffer(kind: .pressStory, companyID: id, title: "t", detail: "d", revenue: 0, cost: 0, fee: 20, saving: 0))
        e.answerDayOffer(take: true)
        e.nextDay()
        let r = try XCTUnwrap(e.dayResult)
        XCTAssertFalse(r.played)
        XCTAssertEqual(e.daysPlayed, 0)
    }

    func testSkippingAnOfferClearsItAndCostsNothing() throws {
        var (e, id) = try world(54)
        setOffer(&e, DayOffer(kind: .bulkOrder, companyID: id, title: "t", detail: "d", revenue: 900, cost: 400, fee: 0, saving: 0))
        let before = try XCTUnwrap(e.state.company(id)).cash
        XCTAssertNil(e.answerDayOffer(take: false))
        XCTAssertNil(e.dayOffer)
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).cash, before, accuracy: 0.001)
    }

    func testAnOfferNeverLapsAndNoSecondOneComesWhileItWaits() throws {
        var (e, id) = try world(55)
        let offer = DayOffer(kind: .bulkOrder, companyID: id, title: "t", detail: "d", revenue: 900, cost: 400, fee: 0, saving: 0)
        setOffer(&e, offer)
        for r in try playDays(&e, 60) { XCTAssertNil(r.offer) }
        XCTAssertEqual(e.dayOffer, offer)
    }

    func testOffersAreRolledForRealAndSurviveASaveAndLoad() throws {
        var (e, _) = try world(56)
        var found: DayOffer?
        for _ in 0..<150 {
            _ = try playDay(&e)
            if let o = e.dayOffer { found = o; break }
        }
        let offer = try XCTUnwrap(found)
        XCTAssertFalse(offer.title.isEmpty)
        XCTAssertEqual(DayOffers.parse(DayOffers.json(offer)), offer)
        XCTAssertEqual(DayLoop.result(e.state)?.offer, offer)
    }
}
