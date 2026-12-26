import XCTest
import GameCore
import Countries
import Employees
import Finance
@testable import Businesses
@testable import Simulation

final class StaffFactsTests: XCTestCase {
    static let payReason = "someone this good usually gets more"

    private func company(_ trade: String, country: String = "NO", seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 200_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("could not start \(trade)") }
        return (e, id)
    }

    private func employed(_ e: GameEngine) -> [Person] {
        e.state.people.values.filter { $0.employerID != 0 && $0.employerID != Hiring.goneElsewhere }.sorted { $0.id < $1.id }
    }

    private func worker(_ e: inout GameEngine, _ id: Int, staffID: Int = 9001, role: String = "tutor", skill: Double, payShare: Double) throws -> Double {
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.companies[i].status = .open
            s[staffAt: i] = [StaffMember(raw: ["id": .number(Double(staffID)), "role": .string(role), "wage": 30000, "w0": .number(Double(s.week))])]
            s.people[staffID] = Person(raw: ["id": .number(Double(staffID)), "name": "Test Person", "age": 30, "role": .string(role), "skill": .number(skill), "hired": .number(Double(id))])
        }
        let city = try XCTUnwrap(e.staffCityPay(companyID: id, staffID: staffID))
        XCTAssertGreaterThan(city, 0)
        setWage(&e, id, staffID, city * payShare)
        return city
    }

    private func setWage(_ e: inout GameEngine, _ id: Int, _ staffID: Int, _ wage: Double) {
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var st = s[staffAt: i]
            if let k = st.firstIndex(where: { $0.id == staffID }) { st[k].monthlyWage = wage }
            s[staffAt: i] = st
        }
    }

    private func managedCafe(seed: Int) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 90_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let cands = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.2), .ok)
        e.hireOpeningTeam(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open, days < 300 { _ = e.nextDay(); days += 1 }
        XCTAssertEqual(e.state.company(id)?.status, .open, "the cafe should have opened")
        return (e, id)
    }

    private func ratios(_ e: GameEngine, _ id: Int) -> [Double] {
        SalesItems.rows(e.state, companyID: id, data: e.data).filter { $0.marketPrice > 0 && SalesItems.refusal(e.state, companyID: id, itemID: $0.id, data: e.data) == nil }.map { $0.price / $0.marketPrice }
    }

    func testPeopleTheGameHiresForYouHaveAFaceAtOnce() throws {
        var (e, id) = try company("cafe")
        e.update { s, d, _ in _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: "barista", count: 2)], data: d) }
        let (tutors, tid) = try company("tutor", seed: 11)
        var t = tutors
        t.update { s, d, _ in _ = CompanySetup.hireTeam(&s, companyID: tid, needs: [(role: "tutor", count: 2)], data: d) }
        for (game, company) in [(e, id), (t, tid)] {
            let staff = game.state.staff(ofBusiness: company)
            XCTAssertGreaterThanOrEqual(staff.count, 2, "the game hired the team")
            for person in employed(game) { XCTAssertNotNil(person.faceKey, "\(person.name), \(person.role), has no face") }
            let faces = employed(game).compactMap { $0.faceKey }
            XCTAssertEqual(Set(faces).count, faces.count, "no two people share a face")
        }
    }

    func testAManagerTheGameAppointsHasAFaceAtOnce() throws {
        var (e, id) = try company("cafe")
        var appointed: Person?
        e.update { s, d, _ in appointed = ManagerModel.fillManager(&s, companyID: id, by: "", why: "", data: d) }
        let manager = try XCTUnwrap(appointed)
        XCTAssertEqual(e.state.company(id)?.managerID, manager.id)
        XCTAssertNotNil(e.state.people[manager.id]?.faceKey)
    }

    func testAnAssistantManagerHasAFaceAtOnce() throws {
        var (e, id) = try company("cafe")
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].status = .open }
        var appointed: Person?
        e.update { s, d, _ in appointed = ManagerModel.fillManager(&s, companyID: id, by: "", why: "", data: d) }
        XCTAssertNotNil(appointed)
        var direct = e
        var first = Person(raw: [:])
        direct.update { s, d, _ in first = ManagerModel.generateCandidate(company: s.company(id), type: "gen", faces: false, state: &s, data: d) }
        XCTAssertNil(direct.state.people[first.id]?.faceKey)
        XCTAssertEqual(direct.hireAssistant(personID: first.id, companyID: id, monthlyWage: first.askingMonthlyWage * 2), .ok)
        XCTAssertNotNil(direct.state.people[first.id]?.faceKey, "hired straight away")
        var second = Person(raw: [:])
        e.update { s, d, _ in second = ManagerModel.generateCandidate(company: s.company(id), type: "gen", faces: false, state: &s, data: d) }
        XCTAssertTrue(e.proposeAssistantManager(companyID: id, personID: second.id, monthlyWage: second.askingMonthlyWage))
        let ask = try XCTUnwrap(e.state.messages.first { $0.companyID == id && $0.status == "open" && $0.actionID == Appointments.kind })
        e.answer(messageID: ask.id, option: 0)
        XCTAssertEqual(e.state.people[second.id]?.employerID, id)
        XCTAssertNotNil(e.state.people[second.id]?.faceKey, "confirmed by the owner")
    }

    func testAnOlderSaveGetsItsMissingFacesWhenItLoads() throws {
        var (e, id) = try company("cafe")
        e.update { s, d, _ in _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: "barista", count: 2)], data: d) }
        var old = e.state
        for person in employed(e) {
            var p = person
            p.raw.removeValue(forKey: "face"); p.raw.removeValue(forKey: "faceW")
            old.people[p.id] = p
        }
        old.rest["faceLocks"] = nil
        XCTAssertFalse(employed(e).isEmpty)
        let loaded = GameEngine(state: old, data: e.data, events: e.events, marketing: e.marketing)
        for person in employed(loaded) { XCTAssertNotNil(person.faceKey, "\(person.name) has no face after loading") }
        let again = GameEngine(state: loaded.state, data: e.data, events: e.events, marketing: e.marketing)
        XCTAssertEqual(again.state, loaded.state, "loading a repaired game changes nothing")
    }

    func testPayAboveTheCityWithHighSkillGivesTheHonestReason() throws {
        var (e, id) = try company("tutor")
        _ = try worker(&e, id, skill: 95, payShare: 1.07)
        let mood = try XCTUnwrap(StaffProfile.mood(e.state, companyID: id, staffID: 9001, data: e.data))
        XCTAssertTrue(mood.bad.contains(Self.payReason), "\(mood.bad)")
        XCTAssertFalse(mood.bad.contains { $0.contains("the job usually pays") })
        XCTAssertTrue(["Unhappy", "Mixed"].contains(mood.word), "the rule is unchanged: \(mood.word)")
        XCTAssertTrue(try XCTUnwrap(e.staffProfile(companyID: id, staffID: 9001)).underpaid)
    }

    func testPerksThatCloseTheGapClearBothTheFlagAndTheReason() throws {
        var (e, id) = try company("tutor")
        let city = try worker(&e, id, skill: 60, payShare: 1)
        let fair = city * (0.7 + 60.0 / 160)
        _ = e.toggleStaffPerk(companyID: id, perk: "health")
        _ = e.toggleStaffPerk(companyID: id, perk: "lunch")
        let co = try XCTUnwrap(e.state.company(id))
        let member = try XCTUnwrap(e.state.staff(of: co).first)
        let worth = StaffPerks.worthMonthly(co, member, currency: e.currency(for: co))
        XCTAssertGreaterThan(worth, 0)
        setWage(&e, id, 9001, fair - city * 0.1 - worth / 2)
        let withPerks = try XCTUnwrap(e.staffProfile(companyID: id, staffID: 9001))
        XCTAssertFalse(withPerks.mood.bad.contains(Self.payReason), "perks count as pay")
        XCTAssertFalse(withPerks.underpaid, "the flag and the mood reason use one gap")
        _ = e.toggleStaffPerk(companyID: id, perk: "health")
        _ = e.toggleStaffPerk(companyID: id, perk: "lunch")
        let without = try XCTUnwrap(e.staffProfile(companyID: id, staffID: 9001))
        XCTAssertTrue(without.mood.bad.contains(Self.payReason))
        XCTAssertTrue(without.underpaid)
    }

    func testANewHireHasHadNoRaise() throws {
        var (e, id) = try company("cafe")
        var p = Person(raw: [:])
        var hired = false
        for _ in 0..<6 where !hired {
            e.update { s, d, _ in p = Hiring.generateCandidate(role: "barista", company: s.company(id), faces: false, state: &s, data: d) }
            hired = e.hire(personID: p.id, companyID: id, monthlyWage: p.askingMonthlyWage * 1.6) == .ok
        }
        XCTAssertTrue(hired)
        let profile = try XCTUnwrap(e.staffProfile(companyID: id, staffID: p.id))
        XCTAssertNil(profile.lastRaiseWeek, "hiring is not a raise")
        let member = try XCTUnwrap(e.state.staff(ofBusiness: id).first { $0.id == p.id })
        XCTAssertEqual(member.lastRaiseWeek, e.state.week, "the mood clock still starts at hiring")
    }

    func testARaiseIsDatedTheWeekItWasGiven() throws {
        var (e, id) = try company("tutor")
        _ = try worker(&e, id, skill: 50, payShare: 1)
        e.update { s, _, _ in s.week = 60 }
        e.update { s, d, _ in StaffTalks.raise(&s, companyIndex: s.companyIndex(id)!, staffID: 9001, percent: 0.01, data: d) }
        XCTAssertEqual(try XCTUnwrap(e.staffProfile(companyID: id, staffID: 9001)).lastRaiseWeek, 60, "a small raise was still given this week")
        XCTAssertEqual(e.state.staff(ofBusiness: id).first?.lastRaiseWeek, 60 - 39, "the mood clock keeps its softer date")
        e.update { s, _, _ in s.week = 70 }
        e.update { s, d, _ in StaffTalks.raise(&s, companyIndex: s.companyIndex(id)!, staffID: 9001, percent: 0.2, data: d) }
        XCTAssertEqual(try XCTUnwrap(e.staffProfile(companyID: id, staffID: 9001)).lastRaiseWeek, 70)
        XCTAssertEqual(e.state.staff(ofBusiness: id).first?.lastRaiseWeek, 70)
    }

    func testAManagerKeepsSettingPricesWhenSomeoneHoldsTheAdvisorDuty() throws {
        var (e, id) = try managedCafe(seed: 6)
        let holder = try XCTUnwrap(e.state.staff(ofBusiness: id).first)
        XCTAssertTrue(e.setDuty(companyID: id, employeeID: holder.id, duty: NewItemOptions.advisorRole))
        XCTAssertTrue(e.hasMarketAdvisor(companyID: id))
        XCTAssertFalse(ratios(e, id).isEmpty)
        e.setDirection(companyID: id, direction: .grow)
        for _ in 0..<7 { _ = e.nextDay() }
        XCTAssertTrue(e.hasMarketAdvisor(companyID: id), "the duty is still held after the week")
        if case .manager = SalesItems.priceSetter(e.state, try XCTUnwrap(e.state.company(id))) {} else { XCTFail("the manager no longer sets the prices") }
        e.update { s, d, _ in ManagerStore.pricing(&s, s.companyIndex(id)!, data: d) }
        XCTAssertTrue(ratios(e, id).allSatisfy { abs($0 - 0.95) < 1e-6 }, "the manager moved the prices one step: \(ratios(e, id))")
    }

    func testCourseOddsAreSpelledOut() throws {
        let (e, id) = try company("tutor")
        let course = try XCTUnwrap(StaffProfile.courses(try XCTUnwrap(e.state.company(id)), data: e.data).first)
        XCTAssertEqual(course.benefit, "Better at the job: 8 times in 10. Nothing: 2 in 10.")
    }

    func testACourseYouCannotPayForTakesNoMoney() throws {
        var (e, id) = try company("tutor")
        _ = try worker(&e, id, skill: 50, payShare: 1.3)
        let course = try XCTUnwrap(StaffProfile.courses(try XCTUnwrap(e.state.company(id)), data: e.data).first)
        e.update { s, _, _ in s.cash = course.cost / 2 }
        let before = e.state.cash
        XCTAssertEqual(e.sendOnCourse(companyID: id, staffID: Optional(9001), courseID: course.id), StaffProfile.CourseResult.cash)
        XCTAssertEqual(e.state.cash, before, accuracy: 0.001)
    }

    func testAFailedCourseIsNotLoggedAsGoodNews() throws {
        var (e, id) = try company("tutor")
        _ = try worker(&e, id, skill: 50, payShare: 1.3)
        let course = try XCTUnwrap(StaffProfile.courses(try XCTUnwrap(e.state.company(id)), data: e.data).first)
        var failed = 0, gained = 0
        for skip in 0..<60 where failed == 0 || gained == 0 {
            var b = e
            b.update { s, _, _ in for _ in 0..<skip { _ = s.random.next() } }
            _ = b.sendOnCourse(companyID: id, staffID: Optional(9001), courseID: course.id)
            guard let after = b.state.staff(ofBusiness: id).first(where: { $0.id == 9001 }),
                  let entry = b.marketEvents(limit: 5).first(where: { $0.employeeID == 9001 && $0.title.hasSuffix("finished a course") }) else { continue }
            XCTAssertFalse(entry.detail.hasSuffix("."), "the sentence is closed where it is shown: \(entry.detail)")
            if after.skillGain == 0 {
                failed += 1
                XCTAssertNotEqual(entry.tone, "good", entry.detail)
            } else {
                gained += 1
                XCTAssertEqual(entry.tone, "good", entry.detail)
            }
        }
        XCTAssertGreaterThan(failed, 0, "no failed course in the sample")
        XCTAssertGreaterThan(gained, 0, "no successful course in the sample")
    }

    func testDutyWordsSayWhatIsAtStake() throws {
        let (e, id) = try company("cafe")
        let roles = e.recommendedRoles(companyID: id)
        func effect(_ role: String) throws -> String { try XCTUnwrap(roles.first { $0.id == role }, role).effect }
        let accountant = try effect("acct"), cleaner = try effect("cleaner"), front = try effect("recept"), marketer = try effect("marketer"), advisor = try effect("advisor")
        XCTAssertEqual(accountant, "Tidy papers. Inspectors find faults 10 fewer times in 100.")
        XCTAssertEqual(cleaner, "Clean rooms. Inspectors find faults 8 fewer times in 100.")
        XCTAssertTrue(front.hasSuffix(" more people get to know you."), front)
        XCTAssertTrue(marketer.hasSuffix("if you work here under 20 hours a week."), marketer)
        XCTAssertTrue(advisor.contains("prices"), advisor)
        for text in [accountant, cleaner, front, marketer, advisor] {
            for old in ["points lower chance", "front door", "somewhere else", "awareness"] { XCTAssertFalse(text.contains(old), text) }
        }
    }

    func testTheWorkReportSaysWhenItComes() throws {
        var (e, id) = try company("tutor")
        _ = try worker(&e, id, skill: 90, payShare: 1.3)
        let profile = try XCTUnwrap(e.staffProfile(companyID: id, staffID: 9001))
        XCTAssertFalse(profile.feedback.enoughToJudge)
        XCTAssertEqual(profile.feedback.summary, "No work report yet. It comes after four weeks of work.")
        XCTAssertEqual(WorkLog.minimumWeeks, 4)
    }

    func testACourseAtTheTopIsNotWorthPaying() {
        XCTAssertEqual(StaffProfile.courseOutlook(performance: 50), .worthwhile)
        XCTAssertEqual(StaffProfile.courseOutlook(performance: 85), .littleToGain)
        XCTAssertEqual(StaffProfile.courseOutlook(performance: 100), .nothingToGain)
    }

    func testOneThreeWayVerdictForTheWork() {
        XCTAssertEqual(WorkerProfiles.verdict(performance: 70, expected: 55), .better)
        XCTAssertEqual(WorkerProfiles.verdict(performance: 55, expected: 55), .expected)
        XCTAssertEqual(WorkerProfiles.verdict(performance: 40, expected: 55), .below)
    }
}
