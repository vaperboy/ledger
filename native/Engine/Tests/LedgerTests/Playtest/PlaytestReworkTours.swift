import XCTest
import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses
import SaveSystem
@testable import Events
@testable import Simulation

final class PlaytestReworkTours: XCTestCase {
    var tour = ""
    var cur: Currency!
    var maxOwnerNew = 0
    var stress = false

    override func setUpWithError() throws { try XCTSkipUnless(PT.enabled, "set LEDGER_PLAYTEST=1") }
    override func tearDown() { Findings.shared.flush(tag: PT.tag + "-rework") }

    func find(_ sev: Int, _ what: String, _ detail: String = "", line: UInt = #line) {
        Findings.shared.add(sev, "rework:\(tour):\(what)", "TOUR \(tour): \(what)", repro: "LEDGER_PLAYTEST=1 swift test --filter PlaytestReworkTours/test\(tour)", file: "see PlaytestReworkTours.swift line \(line)", detail: detail)
    }
    func ex(_ cond: @autoclosure () -> Bool, _ msg: String, sev: Int = 2, line: UInt = #line) {
        if !cond() { find(sev, msg, line: line); XCTFail("\(tour): \(msg)", line: line) }
    }

    func fixture(_ trade: String = "cafe", manager: Bool = false, accountant: Bool = false, weeks: Int = 10, seed: Int = 5) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tour", seed: seed)
        cur = e.homeCurrency
        e.update { s, _, _ in Ledger.move(&s, cur.scaledPrice(60_000_000), why: "Test capital") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID, quickSetup: true) else {
            throw SetupFailure("cannot start \(trade)")
        }
        for _ in 0..<(40 * 7) {
            if e.state.company(id)?.status == .open { break }
            if e.state.day == 0 || e.state.day == 6 {
                _ = e.quickSetupWithinBudget(companyID: id)
                for it in e.openingChecklist(companyID: id) where !it.isDone {
                    if ["rejected", "lapsed", ""].contains(e.documentState(companyID: id, document: it.id).status) { _ = e.applyForDocument(companyID: id, documentID: it.id) }
                }
                _ = e.openCompany(companyID: id)
            }
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            e.nextDay()
        }
        if !accountant { e.update { s, _, _ in if let i = s.companyIndex(id) { s[staffAt: i].removeAll { $0.role == "acct" } } } }
        if manager { hireManager(&e, id) }
        run(&e, weeks: weeks)
        return (e, id)
    }

    @discardableResult
    func hireManager(_ e: inout GameEngine, _ id: Int) -> Int? {
        guard let c = e.searchManagers(companyID: id), let p = c.first else { find(2, "manager search empty"); return nil }
        let r = e.hireManager(personID: p.id, companyID: id, monthlyWage: p.askingMonthlyWage * 1.3)
        if r != .ok { find(2, "hireManager at 1.3x ask refused: \(r)"); return nil }
        return p.id
    }

    func coOwn(_ e: inout GameEngine, _ id: Int, owner pct: Double) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let out = 100 - pct
            let total = CapTable.table(s.companies[i]).total
            _ = CapTable.issue(&s, i, newShares: CapTable.sharesForPercent(out * 0.55, total: total), to: "Ann Partner", paid: 1, extra: ["k27": "growth", "sat": 60])
            _ = CapTable.issue(&s, i, newShares: CapTable.sharesForPercent(out * 0.45, total: CapTable.table(s.companies[i]).total), to: "Bo Capital", paid: 1, extra: ["k27": "div", "sat": 60])
        }
    }

    func history(_ e: inout GameEngine, _ id: Int, profit: Double) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].activityHistory = (0..<6).map { ActivityMonth(monthIndex: $0, revenue: 40_000, profit: profit, retained: 0) }
        }
    }

    @discardableResult
    func run(_ e: inout GameEngine, weeks: Int, answer: Bool = true, extraDaily: ((GameEngine) -> Void)? = nil) -> [Message] {
        var all: [Message] = []
        var ownerNew = 0
        for _ in 0..<(weeks * 7) {
            if answer { for m in e.openDecisions where !m.options.isEmpty { e.answer(messageID: m.id, option: safeOption(m)) } }
            let out = e.nextDay()
            all += out.newMessages
            check(e, out, &ownerNew)
            extraDaily?(e)
            if out.completedWeek {
                if ownerNew > maxOwnerNew { maxOwnerNew = ownerNew }
                if ownerNew >= 6 { find(2, "owner flooded: \(ownerNew) new owner-addressed decisions in one week", "week \(e.state.week)") }
                ownerNew = 0
            }
            if e.state.isGameOver { break }
        }
        return all
    }

    func safeOption(_ m: Message) -> Int {
        let bad = ["sale", "sell", "close", "dismiss", "fire", "replace", "let go", "shut"]
        return m.options.indices.first { i in let l = m.options[i]["l"].string.lowercased(); return !bad.contains { l.contains($0) } } ?? 0
    }

    func check(_ e: GameEngine, _ out: GameEngine.DayOutcome, _ ownerNew: inout Int) {
        let s = e.state
        let g = Ledger.gaps(s)
        if !g.isEmpty { find(1, "ledger gap: \(g.map { "\($0.holder)=\(Int($0.difference))" }.joined(separator: ",").prefix(80))", "week \(s.week)") }
        if s.cash < -s.overdraftLimit - 1 { find(2, "personal cash below the personal overdraft limit (\(Int(s.cash)))", "week \(s.week)") }
        for co in s.companies where co.status.isLive && s.cash < -e.context.overdraftRoom(co, s) * 1.2 - 1 && !stress { find(2, "company cash below its overdraft room (\(co.type))", "week \(s.week) \(Int(s.cash))") }
        var seen = Set<String>()
        for m in out.newMessages {
            let key = "\(m.companyID)|\(m.title)|\(m.body)"
            if !seen.insert(key).inserted { find(2, "duplicate message today: \(normTitle(m.title, names: s.companies.map { $0.name }))") }
            let isDecision = (m.kind == "ask" || m.kind == "decision") && m.status == "open"
            if isDecision && m.isOwnerAddressed { ownerNew += 1 }
            if isDecision && !m.isOwnerAddressed { find(3, "open decision addressed to a desk, not the owner: \(normTitle(m.title, names: s.companies.map { $0.name }))") }
            if !m.isOwnerAddressed && m.handledBy.isEmpty && m.status == "done" { find(3, "desk notice with nobody shown as handling it: \(normTitle(m.title, names: s.companies.map { $0.name }))") }
            if m.sev > 4 || m.sev < 0 { find(2, "severity out of range \(m.sev)") }
        }
        var open = Set<String>()
        for m in s.messages where m.status == "open" {
            let key = "\(m.companyID)|\(m.title)"
            if !open.insert(key).inserted && !m.title.isEmpty { find(2, "two identical open decisions: \(normTitle(m.title, names: s.companies.map { $0.name }))") }
        }
    }

    func saves(_ e: GameEngine, _ what: String) {
        let before = e.playtestHash
        let dir = NSTemporaryDirectory() + "pt-rw-\(UInt32.random(in: 0...UInt32.max))"
        defer { try? FileManager.default.removeItem(atPath: dir) }
        do {
            let store = try SaveStore(directory: URL(fileURLWithPath: dir))
            try store.save(e.state, summary: store.summary(of: e.state, trades: e.data.catalog))
            var b = GameEngine(state: try store.load(), data: e.data, events: e.events, marketing: e.marketing)
            if b.playtestHash != before { find(1, "save round trip differs: \(what)") }
            var a = e
            for _ in 0..<28 { a.nextDay(); b.nextDay() }
            if a.playtestHash != b.playtestHash { find(1, "save round trip diverges after 4 weeks: \(what)") }
        } catch { find(1, "save round trip threw \(error): \(what)") }
    }

    func testOwnerMeetings() throws {
        tour = "OwnerMeetings"
        var (e, id) = try fixture(manager: true, accountant: true, weeks: 12)
        run(&e, weeks: 2)
        let who = e.ownerCounterparts(companyID: id)
        let positions = Set(who.map { $0.position })
        ex(positions == ["manager"], "the manager is the only counterpart")
        for c in who where c.position != "manager" { ex(e.ownerTopics(companyID: id, personID: c.id).isEmpty, "\(c.position) holds no talk of their own") }
        guard let ceo = who.first(where: { $0.position == "manager" }), let sc = e.ownerScene(companyID: id, personID: ceo.id, topic: "review") else { return find(1, "the CEO has no review scene") }
        ex(!sc.lines.isEmpty, "the review has lines")
        for l in sc.lines where l.isEmpty || l.contains("{") || l.contains("NaN") || l.contains("inf ") || l.contains("nil") || l.contains("Optional") { find(2, "review has unclean text", l) }
        ex(sc.choices.allSatisfy { !$0.preview.isEmpty && !$0.label.isEmpty }, "review choices show a preview")
        var choicesRun = 0
        for ch in sc.choices {
            var f = e
            guard let o = f.ownerChoose(companyID: id, personID: ceo.id, topic: "review", choice: ch.id) else { find(1, "review choice \(ch.id) returns nil"); continue }
            choicesRun += 1
            ex(!o.text.isEmpty && ["good", "bad", "n"].contains(o.tone), "outcome text and tone for \(ch.id) (tone \(o.tone))")
            ex(Ledger.gaps(f.state).isEmpty, "ledger after \(ch.id)", sev: 1)
            run(&f, weeks: 3)
            ex(f.state.company(id) != nil, "company still exists after \(ch.id)", sev: 1)
        }
        ex(choicesRun == sc.choices.count && choicesRun >= 7, "every choice of the review plays (\(choicesRun))", sev: 3)
        if let ch = sc.choices.first {
            _ = e.ownerChoose(companyID: id, personID: ceo.id, topic: "review", choice: ch.id)
            let h = e.playtestHash
            let again = e.ownerChoose(companyID: id, personID: ceo.id, topic: "review", choice: ch.id)
            ex(again != nil && again!.text.contains("this quarter") && e.playtestHash == h, "a repeated pick inside the quarter changes nothing")
        }
        run(&e, weeks: OwnerMeetings.cooldownWeeks + 1)
        ex(e.ownerTopics(companyID: id, personID: ceo.id).allSatisfy { $0.waitWeeks == 0 }, "the review opens again after \(OwnerMeetings.cooldownWeeks) weeks")
        ex(e.ownerChoose(companyID: id, personID: 999_999, topic: "review", choice: "dir:lean") == nil, "a person who is not at the company cannot be met")
        saves(e, "after meetings")
    }

    func testCeoVoteSoleOwner() throws {
        tour = "CeoVoteSolo"
        var (e, id) = try fixture(manager: true, accountant: true, weeks: 10)
        let mgr = e.state.company(id)?.managerID
        ex(mgr != nil, "company has a manager to replace")
        let cash0 = e.state.cash + (e.state.cash ?? 0)
        let r = e.proposeCEOChange(companyID: id)
        ex(r == .dismissed, "a sole owner replaces the CEO alone (\(r))")
        ex(e.state.company(id)?.managerID == nil, "manager is gone after dismissal")
        ex(!e.ownerCounterparts(companyID: id).contains { $0.id == mgr }, "dismissed CEO is no longer a counterpart")
        ex(e.state.cash + (e.state.cash ?? 0) <= cash0 + 1, "dismissal does not create money")
        let r2 = e.proposeCEOChange(companyID: id)
        if case .refused = r2 {} else { ex(false, "a second proposal with nobody to replace is refused (\(r2))") }
        let told = run(&e, weeks: 8)
        ex(!told.contains { $0.title.contains("manager has left") }, "after the owner replaces the CEO on purpose there is no \"manager has left\" emergency")
        hireManager(&e, id)
        run(&e, weeks: 4)
        ex(e.proposeCEOChange(companyID: id) == .dismissed, "the next CEO can be replaced too")
        saves(e, "after dismissals")
    }

    func testCeoVoteMajorityOwner() throws {
        tour = "CeoVoteMajority"
        var (e, id) = try fixture(manager: true, accountant: true, weeks: 10)
        coOwn(&e, id, owner: 60)
        history(&e, id, profit: 5_000)
        let own = e.state.company(id)?.ownership ?? 0
        ex(own > 50, "owner keeps a majority after issuing shares (\(Int(own))%)")
        let v = e.ceoVote(companyID: id)
        ex(v.active, "a co-owned company has a binding board")
        ex(v.decidingOwner != nil, "a majority owner is named as the deciding owner")
        ex(v.passes, "the majority owner's yes passes")
        let r = e.proposeCEOChange(companyID: id)
        ex(r == .dismissed, "the majority owner dismisses against co-owners who say no (\(r))")
        ex(e.state.company(id)?.managerID == nil, "manager gone")
        run(&e, weeks: 6)
    }

    func testCeoVoteMinorityFailedAndBlock() throws {
        tour = "CeoVoteMinority"
        var (e, id) = try fixture(manager: true, accountant: true, weeks: 10)
        coOwn(&e, id, owner: 25)
        history(&e, id, profit: 6_000)
        let own = e.state.company(id)?.ownership ?? 100
        ex(own < 50, "owner is a minority (\(Int(own))%)")
        var failedAt: Int?
        for _ in 0..<12 {
            let v = e.ceoVote(companyID: id)
            if !v.passes {
                var f = e
                let m0 = f.state.company(id).map { $0.value("mood").isNull ? 60 : $0.value("mood").double } ?? 60
                let r = f.proposeCEOChange(companyID: id)
                guard case .voteFailed(let pct) = r else { ex(false, "predicted failing vote returns voteFailed (got \(r))"); break }
                ex(pct < 50, "voteFailed reports a minority yes share (\(pct))")
                ex(f.state.company(id)?.managerID != nil, "the CEO stays after a failed vote")
                let m1 = f.state.company(id).map { $0.value("mood").isNull ? 60 : $0.value("mood").double } ?? 60
                ex(m1 < m0, "a failed vote costs the CEO's mood")
                failedAt = f.state.week
                for w in 0..<8 {
                    let r2 = f.proposeCEOChange(companyID: id)
                    if case .blocked(let wk) = r2 { ex(wk == 8 - w, "block shows \(8 - w) weeks left (got \(wk))") }
                    else { ex(false, "proposal \(w) weeks after a failed vote is blocked (got \(r2))") }
                    run(&f, weeks: 1)
                }
                let r3 = f.proposeCEOChange(companyID: id)
                if case .blocked = r3 { ex(false, "the block ends after eight weeks (still \(r3))") }
                ex(Ledger.gaps(f.state).isEmpty, "ledger after failed vote", sev: 1)
                saves(f, "after a failed vote")
                break
            }
            run(&e, weeks: 1)
        }
        ex(failedAt != nil, "co-owners with a profitable company vote the replacement down within 12 weeks", sev: 3)
        history(&e, id, profit: -6_000)
        var passed = false
        for _ in 0..<8 { if e.ceoVote(companyID: id).passes { let r = e.proposeCEOChange(companyID: id); passed = (r == .dismissed); break }; run(&e, weeks: 1) }
        ex(passed, "co-owners agree to replace the CEO of a company that loses money", sev: 3)
    }

    func netBook(_ e: GameEngine, _ id: Int) -> Double { e.state.cash }

    func soldClean(_ e: GameEngine, _ id: Int, _ what: String) {
        ex(e.state.company(id)?.status == .sold, "\(what): company is marked sold (\(e.state.company(id)?.status.rawValue ?? "nil"))")
        ex(!e.isListedInMarketplace(companyID: id), "\(what): listing is gone after the sale")
        ex(Ledger.gaps(e.state).isEmpty, "\(what): ledger consistent after the sale", sev: 1)
    }

    func testSaleQuotes() throws {
        tour = "SaleQuotes"
        let (e, id) = try fixture(manager: true, accountant: true, weeks: 14)
        guard let q = e.publicQuote(companyID: id, percent: 40) else { return find(2, "no public quote") }
        ex(q.pct == 40, "the quote keeps the chosen stake")
        ex(q.youGet <= q.expected + 0.5 && q.tax >= 0 && q.fee >= 0, "you get no more than the expected price")
        ex(q.problem != nil || q.ownershipAfter > 50, "a public offering keeps you above half")
        ex(e.publicQuote(companyID: id, percent: 3)?.pct == 10, "the smallest part to sell is ten percent")
    }

    func testMarketplaceBusinessSale() throws {
        tour = "MarketplaceBusinessSale"
        var (e, id) = try fixture(manager: true, accountant: true, weeks: 16)
        let listed = e.listBusinessAtMarketPrice(companyID: id, markup: 0.6)
        guard let listingID = listed.listingID else { return find(2, "the business could not be listed in Marketplace: \(listed)") }
        ex(e.isListedInMarketplace(companyID: id), "the listing shows in Marketplace")
        ex(e.listBusinessAtMarketPrice(companyID: id).isRefused, "a second listing of the same company is refused")
        var soldIn = 0
        for week in 1...60 {
            run(&e, weeks: 1)
            if e.state.company(id)?.status == .sold { soldIn = week; break }
            if !e.isListedInMarketplace(companyID: id) { _ = e.renewMarketListing(listingID); _ = e.listBusinessAtMarketPrice(companyID: id, markup: 0.6) }
        }
        ex(soldIn > 0, "a computer buyer bids on a fairly priced business within 60 weeks")
        if soldIn > 0 { soldClean(e, id, "marketplace sale"); saves(e, "after the marketplace sale") }
    }

    func payrollShort(_ e: inout GameEngine, _ id: Int, fraction: Double) -> [Message] {
        var seen: [Message] = []
        stress = true; defer { stress = false }
        for _ in 0..<(6 * 7) {
            let room = e.context.overdraftRoom(e.state.company(id)!, e.state)
            e.update { s, _, _ in
                guard let i = s.companyIndex(id) else { return }
                let due = max(s.bills.owed("wages", by: s.companies[i].id), 1)
                let target = -room + due * fraction
                if s.cash > target { Ledger.moveRaw(&s, target - s.cash, businessID: id) }
            }
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") && m.actionID != "pay29s" { e.answer(messageID: m.id, option: 0) }
            let out = e.nextDay()
            var o = 0; check(e, out, &o)
            seen += out.newMessages.filter { $0.actionID == "pay29s" }
        }
        return seen
    }

    func testPayrollShortRouting() throws {
        tour = "PayrollShort"
        for (acct, mgr) in [(true, false), (false, true), (true, true), (false, false)] {
            var (e, id) = try fixture(manager: mgr, accountant: acct, weeks: 12, seed: 5 + (acct ? 1 : 0) + (mgr ? 2 : 0))
            let msgs = payrollShort(&e, id, fraction: 0.7)
            let tag = "acct=\(acct) mgr=\(mgr)"
            guard !msgs.isEmpty else { find(3, "no payroll-short notice when the account held 70% of wages (\(tag))"); continue }
            let weekly = Dictionary(grouping: msgs, by: { $0.week })
            for (w, l) in weekly { ex(l.count <= 1, "at most one payroll-short notice per week (\(l.count) in week \(w), \(tag))") }
            for m in msgs {
                if acct || mgr {
                    if m.isOwnerAddressed { find(2, "payroll short at 70% reached the owner although a desk exists (\(tag))", "week \(m.week) status \(m.status)") }
                    else { ex(m.status == "done" && !m.handledBy.isEmpty && m.audience == "finance", "desk notice is done, handled by someone and addressed to finance (\(tag): \(m.status)/\(m.handledBy)/\(m.audience))") }
                } else {
                    ex(m.isOwnerAddressed && m.status == "open" && m.severity >= 3, "with nobody responsible the owner gets it as an open decision (\(tag): \(m.audience)/\(m.status)/sev\(m.severity))")
                    if m.status == "open" { ex(e.answer(messageID: m.id, option: 0), "the owner can acknowledge the notice") }
                }
            }
            saves(e, "payroll short \(tag)")
        }
        var (e, id) = try fixture(manager: false, accountant: true, weeks: 12, seed: 14)
        let msgs = payrollShort(&e, id, fraction: 0.03)
        if msgs.isEmpty { find(3, "no payroll-short notice at 3% of wages with an accountant") }
        else { ex(msgs.contains { $0.isOwnerAddressed && $0.severity >= 3 }, "a serious shortfall (3% of wages) reaches the owner although an accountant exists") }
        var (m, a) = try fixture(manager: false, accountant: true, weeks: 12, seed: 15)
        m.update { s, _, _ in Ledger.move(&s, cur.scaledPrice(20_000_000), why: "Test capital") }
        guard case .success(let b) = m.startCompany(tradeID: "cafe", cityID: m.state.player.cityID, quickSetup: true) else { return }
        run(&m, weeks: 8)
        m.update { s, _, _ in for id in [a, b] { giveFinanceDesk(&s, id) } }
        m.update { s, d, c in
            for id in [a, b] { Payday.reportShort(&s, s.company(id)!, due: 5000, short: 1000, serious: false, data: d, context: c) }
        }
        let wkNow: Int = m.state.week
        let shared: [Message] = m.state.messages.filter { (x: Message) -> Bool in x.actionID == "pay29s" && x.week == wkNow }
        ex(shared.count == 1, "two short companies in one week share one notice")
    }

    func testUnlocksFollowThePlayer() throws {
        tour = "Unlocks"
        var (e, a) = try fixture(manager: true, accountant: true, weeks: 12)
        let early = e.unlockState(companyID: a)
        ex(early.contains { $0.id == "chain" && !$0.unlocked }, "chain is locked for a 12-week-old company")
        run(&e, weeks: 60)
        let later = e.unlockState(companyID: a)
        let earnedChain = later.first { $0.id == "chain" }?.unlocked ?? false
        if !earnedChain { find(3, "chain unlock not earned after 72 weeks of trading (reason: \(later.first { $0.id == "chain" }?.reason ?? ""))") }
        e.update { s, _, _ in Ledger.move(&s, cur.scaledPrice(20_000_000), why: "Test capital") }
        guard case .success(let b) = e.startCompany(tradeID: "tutor", cityID: e.state.player.cityID, quickSetup: true) else { return find(3, "second company did not start") }
        let sb = e.unlockState(companyID: b)
        for id in ["chain", "franchise", "abroad", "research"] {
            let mine = later.first { $0.id == id }?.unlocked ?? false
            if mine { ex(sb.first { $0.id == id }?.unlocked == true, "\(id) follows the player to a new company") }
        }
        for id in ["board", "dividends"] where later.first(where: { $0.id == id })?.unlocked == true {
            ex(sb.first { $0.id == id }?.unlocked == true, "\(id) follows the player to a new company")
        }
        e.markUnlockShown(id: "chain", companyID: a)
        for _ in 0..<12 { run(&e, weeks: 1) }
        let pend = e.pendingUnlocks().filter { $0.companyID == b }
        for p in pend where ["chain", "franchise", "abroad", "research"].contains(p.id) { find(2, "player-level unlock \(p.id) is announced again for the second company") }
        for p in e.pendingUnlocks() { e.markUnlockShown(id: p.id, companyID: p.companyID) }
        ex(e.pendingUnlocks().isEmpty, "marking every unlock shown clears the list")
        var sold = false
        e.update { s, d, c in sold = CompanySale.completeServerSale(&s, companyID: a, price: CompanySale.estimatedValue(s, companyID: a, data: d), buyer: "Tour buyer", data: d, context: c) }
        if sold {
            for id in ["chain", "franchise", "abroad", "research"] {
                let mine = later.first { $0.id == id }?.unlocked ?? false
                if mine { ex(e.unlockState(companyID: b).first { $0.id == id }?.unlocked == true, "\(id) stays open after the company that earned it is sold") }
            }
        }
        run(&e, weeks: 4)
        saves(e, "after unlocks")
    }

    func testLongPlayFlood() throws {
        tour = "LongPlay"
        for (acct, mgr) in [(false, false), (true, false), (false, true)] {
            var (e, id) = try fixture(manager: mgr, accountant: acct, weeks: 8, seed: 31 + (acct ? 1 : 0) + (mgr ? 2 : 0))
            maxOwnerNew = 0
            var perWeek: [Int] = []
            var week = 0, wk = 0
            for _ in 0..<(104 * 7) {
                for m in e.openDecisions where !m.options.isEmpty { e.answer(messageID: m.id, option: safeOption(m)) }
                let out = e.nextDay()
                var o = 0; check(e, out, &o); wk += o
                if out.completedWeek { perWeek.append(wk); wk = 0; week += 1 }
                if e.state.isGameOver { break }
            }
            let big = perWeek.filter { $0 >= 4 }.count
            ex(big <= 2, "owner gets 4+ new decisions in a week at most twice in two years (acct=\(acct) mgr=\(mgr): \(big), max \(perWeek.max() ?? 0))", sev: 3)
            _ = id
        }
    }
}

extension PlaytestReworkTours {
    func testScratchRework() throws {
        try XCTSkipUnless(PT.env["LEDGER_PT_SCRATCH"] == "1")
        let mode = PT.env["LEDGER_PT_SCRATCH_MODE"] ?? "neg"
        let bot = try PlayBot(Job(country: PT.env["LEDGER_PT_COUNTRY"] ?? "DE", trade: PT.env["LEDGER_PT_TRADE"] ?? "cafe", seed: Int(PT.env["LEDGER_PT_SEED"] ?? "1") ?? 1, policy: .competent, scenario: Scenario(rawValue: PT.env["LEDGER_PT_SCENARIO"] ?? "rework") ?? .rework, years: 1))
        bot.scenarioSetup()
        var shown = 0
        var prevCash = 0.0
        var floodWeek: [String] = []
        for d in 0..<((Int(PT.env["LEDGER_PT_WEEKS"] ?? "45") ?? 45) * 7) {
            if mode == "nw", bot.e.state.week >= 55, bot.e.state.week <= 56 { for m in bot.e.openDecisions { print("S OPEN", bot.e.state.week, bot.e.state.day, m.actionID, m.title.prefix(60), m.options.map { "\($0["l"].string)|cash \(Int($0["fx"]["cash"].double))" }, "pick", bot.pick(m)) } }
            bot.answerAll()
            let before = bot.e.state.cash
            let o = bot.e.nextDay()
            if mode == "neg", bot.e.state.cash < -1, shown < 6 {
                shown += 1
                print("S NEG wk", bot.e.state.week, "day", bot.e.state.day, "cash", Int(before), "->", Int(bot.e.state.cash))
                for l in bot.e.state.statement.suffix(6) { print("S   line", l.week, l.day, Int(l.amount), l.label) }
                for m in o.newMessages.prefix(4) { print("S   msg", m.title) }
            }
            if mode == "flood2" { for m in o.newMessages where (m.kind == "ask" || m.kind == "decision") && m.status == "open" && m.isOwnerAddressed { floodWeek.append("\(m.actionID)|\(m.title.prefix(50))") } }
            if mode == "flood2", o.completedWeek { if floodWeek.count >= 6 { print("S FLOODWEEK", bot.e.state.week, floodWeek.count, floodWeek) }; floodWeek = [] }
            if mode == "flood", bot.e.state.week >= 31 && bot.e.state.week <= 34 { for m in o.newMessages where (m.kind == "ask" || m.kind == "decision") && m.status == "open" && m.isOwnerAddressed { print("S FLOOD wk", bot.e.state.week, m.actionID, m.title.prefix(70)) } }
            if mode == "room", shown < 4, let c = bot.e.state.company(bot.mainID), bot.e.state.cash < -bot.e.context.overdraftRoom(c, bot.e.state) - 1 {
                shown += 1
                print("S ROOM wk", bot.e.state.week, bot.e.state.day, "cash", Int(bot.e.state.cash), "room", Int(bot.e.context.overdraftRoom(c, bot.e.state)), "before", Int(prevCash))
                for t in AccountingLedger.rows(bot.e.state, businessID: c.id).prefix(5) { print("S   TX", t.week, Int(t.amount), t.label) }
                for m in o.newMessages { print("S   MSG", m.title.prefix(60)) }
            }
            if let c = bot.e.state.company(bot.mainID) { prevCash = bot.e.state.cash }
            if mode == "nw", bot.e.state.week >= Int(PT.env["LEDGER_PT_FROM"] ?? "55")!, bot.e.state.week <= Int(PT.env["LEDGER_PT_FROM"] ?? "55")! + 2 { let c = bot.e.state.company(bot.mainID); print("S DAY", bot.e.state.week, bot.e.state.day, "co", Int(bot.e.state.cash ?? 0), "pers", Int(bot.e.state.cash), "msgs", o.newMessages.map { $0.title.prefix(40) }, "stmt", bot.e.state.statement.suffix(2).map { "\(Int($0.amount)) \($0.label)" }) }
            if mode == "nw", o.completedWeek { let c = bot.e.state.company(bot.mainID); print("S NW wk", bot.e.state.week, "nw", Int(bot.e.netWorth.total), "pers", Int(bot.e.state.cash), "co", c?.status.rawValue ?? "-", Int(bot.e.state.cash ?? 0), "route", bot.saleRoute, "sold", bot.soldWeek, "loans", Int(bot.e.state.loans.reduce(0) { $0 + $1.balance })); if bot.e.state.week >= 55 && bot.e.state.week <= 57 { for m in o.newMessages { print("S   MSG", m.title, m.status) }; if let c { for t in AccountingLedger.rows(bot.e.state, businessID: c.id).prefix(12) { print("S   TX", t.week, Int(t.amount), t.label) } } } }
            if o.completedWeek { bot.tend(); bot.midScenario(week: bot.e.state.week); bot.saleWeek() }
        }
    }
}
