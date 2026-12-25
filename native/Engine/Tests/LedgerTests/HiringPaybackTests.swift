import Countries
import XCTest
import GameCore
@testable import Employees
import Finance
@testable import Businesses
@testable import Simulation

final class HiringPaybackTests: XCTestCase {
    private let weeks = 26
    private let turnedAway = 1.6
    private let paybackWeeks = 4...16
    private let widerSample = ["carclean": 30]
    private let requiredRate = 8.0 / 9.0

    private func requiredWinsWithinOneStandardError(of runs: Int) -> Int {
        guard runs > 9 else { return runs - 1 }
        let expected = Double(runs) * requiredRate
        return Int((expected - (expected * (1 - requiredRate)).squareRoot()).rounded(.up))
    }

    private func money(_ e: GameEngine) -> Double { e.netWorth.total - e.netWorth.companies + e.state.companies.reduce(0) { $0 + CompanyFigures.assets($1, in: e.state) - CompanyFigures.billsOwed($1, bills: e.state.bills) } }

    private func run(trade: String, country: String, seed: Int, hires: Bool) throws -> (money: Double, staff: Int, weekly: [Double], hiredWeek: Int?) {
        var weekly: [Double] = []
        var hiredWeek: Int? = nil
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Sim", seed: seed, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false)
        let startStaff = e.state.staff(ofBusiness: e.state.companies.first?.id ?? 0).count
        var tending = ShopTending(levers: hires ? "h" : "")
        tending.staffCap = startStaff + 1
        for day in 0..<(weeks * 7) {
            if day % 7 == 0 {
                ShopTending.pinDemand(&e, share: turnedAway)
                if day > 0 { tending.week(&e) }
            }
            e.ensureDayCard()
            if let card = e.pendingDecision, !card.options.isEmpty { e.deferDecision(messageID: card.id) }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            e.orderWhatIsShort()
            let r = e.nextDay()
            e.payTaxBillIfAffordable()
            if day % 7 == 6 {
                weekly.append(money(e))
                if hiredWeek == nil, (e.state.staff(ofBusiness: e.state.companies.first?.id ?? 0).count) > startStaff { hiredWeek = day / 7 }
            }
            if r.gameOver || e.state.isGameOver { break }
        }
        return (money(e), e.state.staff(ofBusiness: e.state.companies.first?.id ?? 0).count, weekly, hiredWeek)
    }

    private func payback(_ hired: [Double], _ alone: [Double], from week: Int) -> Int? {
        var behind = false
        for w in week..<min(hired.count, alone.count) {
            if hired[w] < alone[w] { behind = true } else if behind { return w - week }
        }
        return behind ? nil : 0
    }

    func testTheBestValueApplicantGivesTheMostWorkForTheWage() {
        func applicant(_ id: Int, skill: Double, ask: Double) -> Person {
            var p = Person(raw: [:])
            p.id = id
            p.skill = skill
            p.askingMonthlyWage = ask
            return p
        }
        let star = applicant(1, skill: 83, ask: 52_100)
        let steady = applicant(2, skill: 50, ask: 40_600)
        XCTAssertGreaterThan(StaffModel.outputFactor(skill: 50) / 40_600, StaffModel.outputFactor(skill: 83) / 52_100)
        XCTAssertEqual(Hiring.bestValue([star, steady]).id, steady.id)
    }

    private func feeForReplacingSomeoneWhoQuit(afterWeeks: Int) throws -> (first: Double, second: Double) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Sim", seed: 1, story: .fresh, tradeID: "barber", companyName: "Sim", tutorial: false)
        for _ in 0..<14 { _ = e.nextDay() }
        let id = try XCTUnwrap(e.state.companies.first).id
        func hire() throws -> Double {
            let cash = e.state.cash
            XCTAssertTrue(ShopTending.hireBest(&e, companyID: id, role: "barber"))
            return cash - e.state.cash
        }
        func quit() throws {
            let worker = try XCTUnwrap(e.state.staff(ofBusiness: id).first).id
            e.update { s, data, _ in
                guard let i = s.companyIndex(id) else { return }
                s[staffAt: i] = s[staffAt: i].map { var m = $0; m.hiredWeek -= afterWeeks; return m }
                StaffRoutine.handle(&s, companyIndex: i, .quit(staffID: worker), data: data)
                StaffRoutine.handle(&s, companyIndex: i, .leave(staffID: worker), data: data)
            }
            XCTAssertTrue(e.state.staff(ofBusiness: id).isEmpty)
        }
        let first = try hire()
        try quit()
        return (first, try hire())
    }

    func testSomeoneWhoQuitsEarlyIsReplacedWithoutASecondFee() throws {
        let early = try feeForReplacingSomeoneWhoQuit(afterWeeks: 7)
        XCTAssertGreaterThan(early.first, 0)
        XCTAssertEqual(early.second, 0, accuracy: 0.001)
        let late = try feeForReplacingSomeoneWhoQuit(afterWeeks: 8)
        XCTAssertGreaterThan(late.second, 0)
    }

    func testHiringAWorkerRaisesWhatTheShopCanServe() throws {
        for trade in ["cafe", "barber", "carclean", "handy"] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Sim", seed: 1, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false)
            for _ in 0..<14 { _ = e.nextDay() }
            let company = try XCTUnwrap(e.state.companies.first)
            let data = e.data
            let bd = try XCTUnwrap(data.catalog[company.type])
            let capacity = { (state: GameState) in CapacityModel.compute(state.companies[0], bd, World(state: state, data: data)) }
            let before = capacity(e.state)
            let neck = try XCTUnwrap(before.bottleneck)
            XCTAssertEqual(neck.kind, .staff, trade)
            let people = e.state.staff(ofBusiness: company.id).count
            XCTAssertTrue(ShopTending.hireBest(&e, companyID: company.id, role: String(neck.key.dropFirst("role:".count))), trade)
            XCTAssertEqual(e.state.staff(ofBusiness: company.id).count, people + 1, trade)
            XCTAssertGreaterThan(capacity(e.state).capacity, before.capacity * 1.1, "\(trade): the new worker serves nobody")
        }
    }

    func testAFullShopThatHiresBeatsOneThatDoesNot() throws {
        let trades = (ProcessInfo.processInfo.environment["LEDGER_HIRE_TRADES"] ?? "cafe,foodtruck,barber,photo,handy,carclean,webdev,boutique").split(separator: ",").map(String.init)
        let jobs = trades.flatMap { trade in ["UK", "US", "NO"].flatMap { country in (1...(widerSample[trade] ?? 3)).flatMap { seed in [false, true].map { (trade: trade, country: country, seed: seed, hires: $0) } } } }
        var finished = [Result<(money: Double, staff: Int, weekly: [Double], hiredWeek: Int?), Error>?](repeating: nil, count: jobs.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: jobs.count) { n in
            let result = Result { try run(trade: jobs[n].trade, country: jobs[n].country, seed: jobs[n].seed, hires: jobs[n].hires) }
            lock.lock(); finished[n] = result; lock.unlock()
        }
        for trade in trades {
            var gains: [Double] = []
            var paybacks: [Int] = []
            var lines: [String] = []
            for country in ["UK", "US", "NO"] {
                for seed in 1...(widerSample[trade] ?? 3) {
                    let pair = try jobs.indices.filter { jobs[$0].trade == trade && jobs[$0].country == country && jobs[$0].seed == seed }.map { try XCTUnwrap(finished[$0]).get() }
                    let alone = pair[0], hired = pair[1]
                    XCTAssertNotNil(hired.hiredWeek, "\(trade) \(country) seed \(seed): the full shop never hired")
                    let pay = hired.hiredWeek.flatMap { payback(hired.weekly, alone.weekly, from: $0) }
                    if let pay { paybacks.append(pay) }
                    gains.append(hired.money - alone.money)
                    lines.append("\(trade) \(country) seed \(seed): \(Int(hired.money - alone.money)) payback \(pay.map(String.init) ?? "never")")
                }
            }
            print("HIRING " + lines.joined(separator: "; "))
            XCTAssertGreaterThanOrEqual(gains.filter { $0 > 0 }.count, requiredWinsWithinOneStandardError(of: gains.count), "\(trade): hiring lost money in a shop turning customers away: " + lines.joined(separator: "; "))
            XCTAssertGreaterThan(gains.sorted()[gains.count / 2], 0, "\(trade): " + lines.joined(separator: "; "))
            XCTAssertGreaterThanOrEqual(paybacks.count, requiredWinsWithinOneStandardError(of: gains.count), "\(trade): " + lines.joined(separator: "; "))
            XCTAssertTrue(paybacks.sorted().dropFirst(paybacks.count / 2).first.map { paybackWeeks.contains($0) } ?? false, "\(trade): a hire pays back in \(paybackWeeks.lowerBound) to \(paybackWeeks.upperBound) weeks: " + lines.joined(separator: "; "))
        }
    }
}
