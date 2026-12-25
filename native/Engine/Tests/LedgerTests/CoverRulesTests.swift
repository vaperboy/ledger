import XCTest
import Foundation
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

extension GameEngine {
    @discardableResult
    mutating func toggleInsurancePolicy(companyID: Int, product: String) -> CoverResult {
        guard let kind = CoverKind(rawValue: product), let co = state.company(companyID) else { return .unknown }
        guard Cover.isOn(co, kind) else { return setCover(companyID: companyID, kind: kind, level: .full) }
        return cancelCover(companyID: companyID, kind: kind) == .removed ? .done : .unknown
    }
}

final class CoverRulesTests: XCTestCase {
    private func company(_ trade: String = "cafe", country: String = "US", seed: Int = 11, workers: Int = 3) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Cover", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 5_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
            if let i = s.companyIndex(id) {
                s.companies[i].status = .open
                for n in 0..<workers {
                    s[staffAt: i].append(StaffMember(raw: ["id": .number(900_000 + Double(n)), "role": .string("barista"), "wage": 2_400]))
                }
            }
        }
        XCTAssertGreaterThan(id, 0)
        return (e, id)
    }

    private func rows(_ e: GameEngine, _ id: Int) -> [InsurancePolicyRow] { e.coverageOverview(companyID: id)?.policies ?? [] }

    private func row(_ e: GameEngine, _ id: Int, _ kind: CoverKind) throws -> InsurancePolicyRow {
        try XCTUnwrap(rows(e, id).first { $0.id == kind.rawValue })
    }

    private func damage(_ e: inout GameEngine, _ id: Int, _ kind: CoverKind, _ amount: Double) -> Double {
        var paid = 0.0
        e.update { s, data, _ in
            Payments.companyPays(&s, companyID: id, amount: amount, category: "loss", label: "Test loss")
            paid = Cover.claim(&s, companyID: id, kind, damage: amount, data: data)
        }
        return paid
    }

    private func reliable(_ e: inout GameEngine, _ id: Int) {
        e.update { s, _, _ in
            s.companies[s.companyIndex(id)!].set(CompanyKey.insurer, .object(["id": .string("atlas"), "name": .string("Atlas Insurance"), "premM": .number(1), "payM": .number(1), "rating": .number(5)]))
        }
    }

    func testEveryOfferedCoverCanPayForSomethingThatHappensToThatTrade() throws {
        let (e, id) = try company("cafe")
        var missing: [String] = []
        for trade in e.data.catalog.order {
            let definition = try XCTUnwrap(e.data.catalog[trade])
            var state = e.state
            let i = try XCTUnwrap(state.companyIndex(id))
            state.companies[i].type = trade
            state.companies[i].set(CompanyKey.insurance, .object([:]))
            var sources: Set<CoverKind> = [.injury, .vehicles]
            if WeatherEvents.physical(state, state.companies[i], e.data) { sources.insert(.fire) }
            var events: [GameEvent] = definition.eventIDs.compactMap { e.events[$0] }.filter { $0.appliesTo(definition) }
            events += EventPack.events.filter { EventPack.appliesTo($0, trade: definition, country: "US") }.map(\.event)
            for event in events {
                if event.id == "g_lawsuit" { sources.insert(.claims) }
                for fx in event.options.map(\.effects) + [event.automaticEffects] {
                    if !fx["close"].isNull { sources.insert(.closed) }
                    if !fx["stock"].isNull { sources.insert(.fire) }
                    let costs = !fx["loss"].isNull || !fx["gamble"]["ok"]["loss"].isNull || !fx["gamble"]["bad"]["loss"].isNull
                    if costs, let kind = CoverKind.forEvent(event.id, category: event.category) { sources.insert(kind) }
                }
            }
            for kind in CoverKind.allCases where Cover.offered(kind, state.companies[i], state, data: e.data) && !sources.contains(kind) {
                missing.append("\(trade) \(kind.rawValue)")
            }
        }
        XCTAssertEqual(missing, [])
    }

    func testTheCoversOfferedFitTheTrade() throws {
        let (cafe, c) = try company("cafe")
        let cafeKinds = Set(rows(cafe, c).map(\.id))
        XCTAssertEqual(cafeKinds, ["fire", "theft", "injury", "claims", "closed"])
        let (web, w) = try company("webshop")
        XCTAssertTrue(rows(web, w).map(\.id).contains("cyber"))
        XCTAssertTrue(rows(web, w).map(\.id).contains("closed"))
        let (courier, v) = try company("courier")
        XCTAssertFalse(try XCTUnwrap(courier.state.company(v)).id == 0)
        XCTAssertEqual(rows(courier, v).map(\.id).contains("vehicles"), !courier.state.vehicles(of: v).isEmpty)
        XCTAssertFalse(rows(courier, v).map(\.id).contains("theft"))
        XCTAssertFalse(rows(courier, v).map(\.id).contains("claims"))
        var none = cafe
        XCTAssertEqual(none.setCover(companyID: c, kind: .vehicles, level: .full), .unknown)
        XCTAssertEqual(none.setCover(companyID: c, kind: .cyber, level: .full), .unknown)
    }

    func testCoversAreSplitIntoThoseThatApplyToTheCompanyAndTheRestWithTheirRisks() throws {
        let (cafe, c) = try company("cafe")
        let applying = rows(cafe, c).map(\.id)
        let others = cafe.coversNotApplying(companyID: c).map(\.id)
        XCTAssertTrue(others.contains("vehicles"))
        XCTAssertTrue(others.contains("cyber"))
        XCTAssertEqual(Set(applying).union(others), Set(CoverKind.allCases.map(\.rawValue)))
        XCTAssertTrue(Set(applying).isDisjoint(with: others))
        let name = try XCTUnwrap(cafe.state.company(c)).name
        XCTAssertTrue(cafe.coverRisks(companyID: c, kind: .injury).contains("Someone on the staff of \(name) is hurt at work."))
        XCTAssertFalse(cafe.coverRisks(companyID: c, kind: .theft).isEmpty)
        XCTAssertTrue(cafe.coverRisks(companyID: c, kind: .vehicles).isEmpty)
        XCTAssertTrue(cafe.coverRisks(companyID: c, kind: .theft).allSatisfy { !$0.contains("{") })
    }

    func testBuyingPaysTheFirstWeekOnceAndTheWeekRunDoesNotChargeItAgain() throws {
        var (e, id) = try company()
        let cash = e.state.cash
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .full), .done)
        let paid = cash - e.state.cash
        XCTAssertEqual(paid, try row(e, id, .fire).weeklyPremium, accuracy: 0.51)
        let rates = e.marketing.coverRates
        var charged = 0.0
        e.update { s, data, _ in
            let before = s.cash
            Cover.weeklyCharge(&s, s.companyIndex(id)!, rates: rates, data: data)
            charged = before - s.cash
        }
        XCTAssertEqual(charged, 0, accuracy: 0.01)
        e.update { s, data, _ in
            s.week += 1
            let before = s.cash
            Cover.weeklyCharge(&s, s.companyIndex(id)!, rates: rates, data: data)
            charged = before - s.cash
        }
        XCTAssertEqual(charged, paid, accuracy: 0.51)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAnInsuredLossPaysTheLossLessTheOwnShareAndOnlyOnce() throws {
        var (e, id) = try company()
        reliable(&e, id)
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .full), .done)
        reliable(&e, id)
        let own = try row(e, id, .fire).ownShare
        let cash = e.state.cash
        let paid = damage(&e, id, .fire, 20_000)
        XCTAssertEqual(paid, 20_000 - own, accuracy: 1)
        XCTAssertEqual(e.state.cash, cash - 20_000, accuracy: 0.01)
        e.payOpenClaims()
        XCTAssertEqual(e.state.cash, cash - own, accuracy: 1)
        e.payOpenClaims()
        XCTAssertEqual(e.state.cash, cash - own, accuracy: 1)
        XCTAssertEqual(e.insuranceClaims().count, 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testWithoutCoverThePlayerPaysAllOfIt() throws {
        var (e, id) = try company()
        let cash = e.state.cash
        XCTAssertEqual(damage(&e, id, .fire, 20_000), 0)
        e.payOpenClaims()
        XCTAssertEqual(e.state.cash, cash - 20_000, accuracy: 0.01)
        XCTAssertTrue(e.insuranceClaims().isEmpty)
    }

    func testTooLowAnAmountPaysOnlyPartAndNeverMoreThanTheAmount() throws {
        XCTAssertEqual(Cover.payout(loss: 10_000, amount: 50_000, full: 100_000, own: 1_000), 4_500)
        XCTAssertEqual(Cover.payout(loss: 10_000, amount: 100_000, full: 100_000, own: 1_000), 9_000)
        XCTAssertEqual(Cover.payout(loss: 500_000, amount: 100_000, full: 100_000, own: 1_000), 100_000)
        XCTAssertEqual(Cover.payout(loss: 800, amount: 100_000, full: 100_000, own: 1_000), 0)
        var (low, id) = try company()
        var full = low
        XCTAssertEqual(low.setCover(companyID: id, kind: .fire, level: .half), .done)
        XCTAssertEqual(full.setCover(companyID: id, kind: .fire, level: .full), .done)
        reliable(&low, id); reliable(&full, id)
        XCTAssertLessThan(try row(low, id, .fire).weeklyPremium, try row(full, id, .fire).weeklyPremium)
        XCTAssertTrue(try row(low, id, .fire).isUnderInsured)
        XCTAssertLessThan(damage(&low, id, .fire, 20_000), damage(&full, id, .fire, 20_000))
    }

    func testCoverBoughtAfterTheDamagePaysNothing() throws {
        var (e, id) = try company()
        XCTAssertEqual(damage(&e, id, .fire, 30_000), 0)
        let cash = e.state.cash
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .full), .done)
        XCTAssertTrue(e.insuranceClaims().isEmpty)
        e.payOpenClaims()
        XCTAssertLessThan(e.state.cash, cash)
    }

    func testCoverCannotBeAddedOrRaisedWhileAMatterIsOpen() throws {
        var (e, id) = try company()
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .half), .done)
        var message = 0
        e.update { s, _, _ in
            message = s.postEvent(kind: "decision", from: "Co", title: "Break-in", body: "b", companyID: id, tone: "bad", status: "open",
                                  options: [.option("Take the loss", "", effects: ["loss": .number(-5_000)]), .option("Wait", "")], event: "g_theft")
            if let k = s.messages.firstIndex(where: { $0.id == message }) { s.messages[k].set("cat", "prop") }
        }
        XCTAssertTrue(try row(e, id, .theft).isBlocked)
        XCTAssertEqual(e.setCover(companyID: id, kind: .theft, level: .full), .blocked)
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .full), .done)
        e.update { s, _, _ in if let k = s.messages.firstIndex(where: { $0.id == message }) { s.messages[k].status = "done" } }
        XCTAssertEqual(e.setCover(companyID: id, kind: .theft, level: .full), .done)
    }

    func testAStormWarningOrACourtCaseBlocksTheCoverThatWouldPay() throws {
        var (e, id) = try company()
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .half), .done)
        e.update { s, _, _ in
            s.postEvent(kind: "ask", from: "Weather service", title: "Storm", body: "b", companyID: id, tone: "bad", status: "open",
                        options: [.option("Secure", ""), .option("Risk", "")], action: WeatherEvents.prepareAction, data: .object(["cos": .array([.number(Double(id))])]))
            s.rest["court16"] = .array([.object(["co": .number(Double(id)), "w": .number(Double(s.week + 8))])])
        }
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .full), .blocked)
        XCTAssertEqual(e.setCover(companyID: id, kind: .claims, level: .full), .blocked)
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .half), .done)
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: "fire"), .done)
        XCTAssertFalse(try row(e, id, .fire).isOn)
    }

    func testPriceFollowsSizeSafetyHistoryAndCity() throws {
        var (e, id) = try company()
        let before = try row(e, id, .theft).options[1].weeklyPremium
        var bigger = e
        bigger.update { s, _, _ in s.companies[s.companyIndex(id)!].inventory += 2_000_000 }
        XCTAssertGreaterThan(try row(bigger, id, .theft).options[1].weeklyPremium, before)
        var safer = e
        XCTAssertEqual(safer.fitAlarms(companyID: id), .done)
        XCTAssertLessThan(try row(safer, id, .theft).options[1].weeklyPremium, before)
        XCTAssertEqual(safer.fitAlarms(companyID: id), .unknown)
        var claimed = e
        claimed.update { s, _, _ in
            _ = Claims.file(&s, ClaimDraft(companyID: id, product: "theft", title: "t", place: "p", damage: 1_000, approved: 1_000, insured: 10_000, reliability: 1))
        }
        XCTAssertGreaterThan(try row(claimed, id, .theft).options[1].weeklyPremium, before)
        var worn = e
        let fire = try row(e, id, .fire).options[1].weeklyPremium
        worn.update { s, _, _ in
            var records = s.equipmentRecords(of: id)
            for (key, _) in records.object { records[key]["cond"] = 0.2 }
            s.setEquipmentRecords(records, for: id)
        }
        XCTAssertGreaterThan(try row(worn, id, .fire).options[1].weeklyPremium, fire)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].set(CompanyKey.insurance, .object([:])) }
    }

    func testThePriceIsFixedUntilTheRenewalWhichSendsOneReminderAndThenReprices() throws {
        var (e, id) = try company()
        XCTAssertEqual(e.setCover(companyID: id, kind: .fire, level: .full), .done)
        let first = try row(e, id, .fire)
        let renewal = try XCTUnwrap(first.renewalDay)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].inventory += 3_000_000 }
        XCTAssertEqual(try row(e, id, .fire).weeklyPremium, first.weeklyPremium)
        func reminders() -> Int { e.state.messages.filter { $0.title.contains("renews in") }.count }
        e.settlePolicyDates()
        XCTAssertEqual(reminders(), 0)
        e.update { s, _, _ in s.week = (renewal - Cover.reminderDays) / 7 + 1; s.day = 0 }
        e.settlePolicyDates()
        e.settlePolicyDates()
        XCTAssertEqual(reminders(), 1)
        e.update { s, _, _ in s.week = renewal / 7 + 1; s.day = 0 }
        e.settlePolicyDates()
        let after = try row(e, id, .fire)
        XCTAssertGreaterThan(try XCTUnwrap(after.renewalDay), renewal)
        XCTAssertGreaterThan(after.weeklyPremium, first.weeklyPremium)
        XCTAssertGreaterThan(after.insuredAmount, first.insuredAmount)
    }

    func testWorkInjuriesAndVehicleAccidentsCheckTheCover() throws {
        var (e, id) = try company()
        reliable(&e, id)
        XCTAssertEqual(e.setCover(companyID: id, kind: .injury, level: .full), .done)
        reliable(&e, id)
        let cash = e.state.cash
        e.update { s, data, _ in Accidents.injure(&s, companyID: id, cost: 9_000, data: data) }
        XCTAssertEqual(e.state.cash, cash - 9_000, accuracy: 0.01)
        XCTAssertEqual(e.insuranceClaims().first?.product, "injury")
        e.update { s, data, _ in Accidents.crash(&s, companyID: id, vehicle: "Van", cost: 4_000, data: data) }
        XCTAssertEqual(e.insuranceClaims().count, 1)
        XCTAssertEqual(Accidents.injuryYearOdds(workers: 0, family: "venue"), 0)
        XCTAssertGreaterThan(Accidents.injuryYearOdds(workers: 5, family: "project"), Accidents.injuryYearOdds(workers: 5, family: "svc"))
        XCTAssertGreaterThan(Accidents.crashYearOdds(vehicles: 3), Accidents.crashYearOdds(vehicles: 1))
    }

    func testAccidentsHappenOverTheYearsOnceInsuranceIsOpen() throws {
        var (e, id) = try company()
        var hurt = 0
        var firstHalfYear = 0
        e.update { s, data, _ in
            s.rest[FeatureUnlocks.allOpenKey] = true
            for offset in 0..<200 {
                var young = s
                young.seed = s.seed + offset
                if let i = young.companyIndex(id) { young.companies[i].openedWeek = young.week }
                let before = young.messages.count
                for _ in 0..<Accidents.openingGraceWeeks {
                    Accidents.weekly(&young, data: data)
                    young.week += 1
                }
                firstHalfYear += young.messages.count - before
            }
            for _ in 0..<2_000 {
                s.week += 1
                let top = s.messages.map(\.id).max() ?? 0
                Accidents.weekly(&s, data: data)
                hurt += s.messages.filter { $0.id > top && $0.companyID == id && $0.title.contains("hurt") }.count
            }
        }
        XCTAssertGreaterThan(hurt, 0)
        XCTAssertEqual(firstHalfYear, 0)
    }

    func testAnEventThatClosesTheBusinessPaysLostIncomeOnlyWithThatCover() throws {
        var (e, id) = try company()
        reliable(&e, id)
        XCTAssertEqual(e.setCover(companyID: id, kind: .closed, level: .full), .done)
        reliable(&e, id)
        e.update { s, data, _ in _ = Cover.claim(&s, companyID: id, .closed, damage: 30_000, book: "rev", data: data) }
        XCTAssertEqual(e.insuranceClaims().first?.product, "closed")
        XCTAssertEqual(CoverKind.forEvent("p_power_cut", category: "bi"), .closed)
        XCTAssertEqual(CoverKind.forEvent("r_robbery", category: "prop"), .theft)
        XCTAssertEqual(CoverKind.forEvent("g_fire", category: "prop"), .fire)
        XCTAssertEqual(CoverKind.forEvent("t_injury", category: "liab"), .injury)
        XCTAssertEqual(CoverKind.forEvent("l_accident", category: "prop"), .vehicles)
        XCTAssertEqual(CoverKind.forEvent("c_malprac", category: "prof"), .claims)
        XCTAssertEqual(CoverKind.forEvent("p_ransomware", category: "cyber"), .cyber)
        XCTAssertNil(CoverKind.forEvent("g_latepay", category: "none"))
    }

    func testCancellingStopsTheChargeAndTheCover() throws {
        var (e, id) = try company()
        XCTAssertEqual(e.setCover(companyID: id, kind: .theft, level: .full), .done)
        XCTAssertEqual(e.cancelCover(companyID: id, kind: .theft), .removed)
        XCTAssertEqual(e.cancelCover(companyID: id, kind: .theft), .unknown)
        XCTAssertEqual(damage(&e, id, .theft, 9_000), 0)
        XCTAssertTrue(e.state.company(id)?.value(Cover.records).object.isEmpty ?? false)
    }
}
