import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class TeamPagesTests: XCTestCase {
    private func face(_ id: Int, issue: String? = nil) -> TeamWallSummary.Face {
        TeamWallSummary.Face(id: id, name: "Jonas Berg", firstName: "Jonas", role: "barista", roleName: "Barista", face: nil, mood: nil, moodWord: "Content",
                             monthlyWage: 1000, onNotice: false, issue: issue, note: TeamWallSummary.note(word: "Content", issue: issue, reason: nil))
    }

    private func wall(open: Int, toCheck: [TeamWallSummary.Face]) -> TeamWallSummary {
        TeamWallSummary(companyID: 1, currencyCode: "GBP", headcount: 3, monthlyCost: 3000, manager: nil, toCheck: toCheck, everyone: [], groups: [],
                        hireBlock: nil, canLayOff: true, layoffCounts: [1],
                        openRoles: open > 0 ? [TeamNeedSummary.Role(id: "barista", name: "Barista", count: open, pay: 2000)] : [])
    }

    func testTheHeadlineSaysWhatIsWrong() {
        XCTAssertEqual(wall(open: 2, toCheck: []).headline, "2 places are empty")
        XCTAssertEqual(wall(open: 1, toCheck: [face(1, issue: "tired")]).headline, "1 place is empty")
        XCTAssertEqual(wall(open: 0, toCheck: [face(1, issue: "tired")]).headline, "Jonas needs you")
        XCTAssertEqual(wall(open: 0, toCheck: [face(1, issue: "tired")]).subline, "Jonas: tired.")
        XCTAssertEqual(wall(open: 0, toCheck: []).headline, "Everyone is in place")
    }

    func testMoodIsInPlainWords() {
        XCTAssertEqual(TeamWallSummary.note(word: "Unhappy", issue: nil, reason: "someone this good usually gets more"), "Someone this good usually gets more")
        XCTAssertEqual(TeamWallSummary.note(word: "Happy", issue: nil, reason: nil), "Happy")
        XCTAssertEqual(TeamWallSummary.note(word: "Mixed", issue: "off sick", reason: "no raise for over a year"), "Off sick")
        XCTAssertEqual(WorkerProfileSummary.contractLine(type: "Permanent", warnings: 0), "Permanent, no warnings")
        XCTAssertEqual(WorkerProfileSummary.contractLine(type: "Permanent", warnings: 2), "Permanent, 2 warnings")
    }

    func testPerkAndLayoffWords() {
        XCTAssertEqual(PerksSummary.signedPercent(-0.31), "\u{2212}31%")
        XCTAssertEqual(PerksSummary.signedPercent(0), "0%")
        XCTAssertEqual(LayoffPage.letGoTitle(1), "Let them go")
        XCTAssertEqual(LayoffPage.timeHere(3), "3 weeks here")
        XCTAssertEqual(LayoffPage.timeHere(18), "4 months here")
        XCTAssertEqual(WorkerProfileSummary.skillText(4), "4 of 5")
        XCTAssertEqual(LayoffPage.letGoTitle(2), "Let both go")
        XCTAssertEqual(LayoffPage.letGoTitle(3), "Let all 3 go")
    }

    func testHoursTenureAndPayReadTheSameEverywhere() {
        XCTAssertEqual(HireWords.hours(37.5), "37.5 hours a week")
        XCTAssertEqual(HireWords.hoursNumber(37.5), "37.5")
        XCTAssertEqual(HireWords.tenure(0), "started this week")
        XCTAssertEqual(HireWords.tenure(1), "1 week here")
        XCTAssertEqual(LayoffPage.timeHere(0), "started this week")
        XCTAssertTrue(WorkerProfileSummary.payGap(107, city: 100).hasSuffix(" more than the city average pay"))
        XCTAssertTrue(WorkerProfileSummary.payGap(93, city: 100).hasSuffix(" less than the city average pay"))
        XCTAssertEqual(WorkerProfileSummary.raiseAge(nil), "No raise yet")
        XCTAssertEqual(WorkerProfileSummary.raiseAge(0), "This week")
        XCTAssertEqual(WorkerProfileSummary.raiseAge(1), "1 week ago")
        XCTAssertEqual(WorkerProfileSummary.noticeText(quit: 4, dismissal: 1), "If they quit: 4 weeks. If you let them go without a good reason: 1 week.")
    }

    func testAChipAndItsSentenceAgree() {
        XCTAssertEqual(WorkerProfileSummary.verdictChip(.better), "Better than expected")
        XCTAssertEqual(WorkerProfileSummary.verdictLine(.better), "Better than the pay asks")
        XCTAssertEqual(WorkerProfileSummary.verdictChip(.expected), "As expected")
        XCTAssertEqual(WorkerProfileSummary.verdictChip(.below), "Below expected")
        XCTAssertEqual(WorkerProfileSummary.moodReason(word: "Unhappy", reason: "tired"), "Tired")
        XCTAssertNil(WorkerProfileSummary.moodReason(word: "Happy", reason: "tired"))
        XCTAssertEqual(WorkerProfileSummary.moodHeading("Unhappy"), "Why they are unhappy")
        XCTAssertEqual(WorkerProfileSheet.Step.course.title, "Course or extra duty")
        XCTAssertNil(WorkerProfileSheet.Step.profile.title)
    }

    func testCourseNewsIsNotGoodNewsWhenNothingWasGained() {
        XCTAssertEqual(WorkerProfileSummary.courseNews("Course", result: "Nothing sticks. Wasted money", gained: false, poached: false).text, "Course: Nothing sticks. Wasted money.")
        XCTAssertEqual(WorkerProfileSummary.courseNews("Course", result: "Nothing sticks. Wasted money", gained: false, poached: false).tone, "n")
        XCTAssertEqual(WorkerProfileSummary.courseNews("Course", result: "Great result", gained: true, poached: true).tone, "warn")
        XCTAssertEqual(WorkerProfileSummary.courseRowLine(.littleToGain), "Already top skill, little to gain")
    }

    func testTeamSummaryCountsTheOpenPlaces() throws {
        let e = try GameEngine.showcase(wealthy: false)
        for co in e.state.liveCompanies where co.status == .open {
            let s = try XCTUnwrap(TeamWallSummary.make(e, companyID: co.id))
            XCTAssertEqual(s.openRoles, TeamNeedSummary.openRoles(e, companyID: co.id), co.name)
            XCTAssertEqual(TeamPaySummary.make(e, companyID: co.id).people.count, s.people, co.name)
        }
    }

    func testSoldOutPeopleDidNotGiveUpWaiting() {
        var need = TeamNeedSummary(roles: [], candidates: [], lost: 0, soldOut: 4, block: nil)
        XCTAssertEqual(need.reason, "4 customers found it sold out on the last day. Order more stock.")
        XCTAssertEqual(need.headline, "No staff yet")
        need.lost = 2
        XCTAssertEqual(need.headline, "2 customers gave up waiting")
        XCTAssertEqual(need.reason, "That was yesterday. You have no staff yet.")
        var team = wall(open: 0, toCheck: [])
        team.soldOut = 1
        XCTAssertEqual(team.subline, "1 customer found it sold out on the last day. Order more stock.")
        XCTAssertEqual(HireWorkersView.headline(0), "Who do you need?")
    }

    func testTheManagerIsCountedInThePeopleLine() {
        var team = wall(open: 0, toCheck: [])
        team.headcount = 1
        team.manager = face(2)
        XCTAssertTrue(PayWords.team(team.people, inAll: "7").hasPrefix("2 people"))
    }

    func testSuggestedRolesAreNotCalledEmptyPlaces() {
        var team = wall(open: 0, toCheck: [])
        team.openRoles = [TeamNeedSummary.Role(id: "cleaner", name: "Cleaner", count: 1, pay: 2000, suggested: true)]
        XCTAssertEqual(team.openPlaces, 0)
        XCTAssertEqual(team.headline, "Everyone is in place")
    }

    func testYouRunItIsSaidOnlyWhenNothingElseIsWrong() {
        var team = wall(open: 0, toCheck: [])
        team.ownHours = 20
        XCTAssertEqual(team.subline, "You run it yourself, 20 hours of your week.")
        team.lost = 3
        XCTAssertEqual(team.subline, "3 customers gave up waiting on the last day.")
    }

    func testAPersonWhoWantsMorePaySaysSoWithoutASkill() {
        var who = face(1)
        who.skill = "4 of 5 skill"
        XCTAssertEqual(who.line, "Content, 4 of 5 skill")
        who.wantsPay = true
        who.note = "Would like more pay"
        XCTAssertEqual(who.line, "Would like more pay")
    }

    func testMissingPeopleAreSaidPlainly() {
        XCTAssertEqual(TeamWords.missing([]), "Nobody is missing")
        XCTAssertEqual(TeamWords.missing([(name: "Barista", count: 1)]), "One barista is missing")
        XCTAssertEqual(TeamWords.missing([(name: "Barista", count: 2)]), "Two baristas are missing")
        XCTAssertEqual(TeamWords.missing([(name: "Barista", count: 1), (name: "Cook", count: 1)]), "A barista and a cook are missing")
        XCTAssertEqual(TeamWords.missing([(name: "Barista", count: 2), (name: "Cook", count: 1)]), "3 people are missing")
        XCTAssertEqual(TeamWords.plural("Salesperson"), "Salespeople")
        XCTAssertEqual(TeamWords.finding(2, fee: "7"), "Finding both costs 7, once.")
        XCTAssertEqual(TeamWords.cityGap(0), "City average")
        XCTAssertEqual(TeamWords.cityGap(-6), "6% below average")
        XCTAssertEqual(TeamWords.emptyPlaces(4), "4 places are empty")
        XCTAssertEqual(TeamWords.fullLine(home: false, capacity: 2), "It has 2 desks and both are taken.")
        XCTAssertEqual(TeamWords.deskUsers(["Piotr", "Eva"]), "Piotr and Eva use one each")
    }

    func testPayRulesHeadlinesOnlyPraiseWhenItIsTrue() {
        XCTAssertEqual(PayRulesWords.headline(hasMinimum: true, below: 0, hasStaff: true), "You follow the pay rules")
        XCTAssertEqual(PayRulesWords.headline(hasMinimum: true, below: 1, hasStaff: true), "1 person gets less than the least pay")
        XCTAssertEqual(PayRulesWords.headline(hasMinimum: true, below: 0, hasStaff: false), "These are the pay rules")
        XCTAssertEqual(PayRulesWords.headline(hasMinimum: false, below: 0, hasStaff: true), "This country has no least pay")
    }

    func testOneCustomerIsSingular() {
        XCTAssertEqual(CompanyHourWords.row(9, customers: 1, staff: nil), "9:00: 1 customer")
        XCTAssertEqual(CompanyHourWords.row(9, customers: 2, staff: 1), "9:00: 2 customers, 1 staff")
    }

    func testRoleNamesDoNotBreakInTheMiddle() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let words: [String] = e.data.catalog.tables.roles.values.flatMap { $0.name.split(separator: " ").map(String.init) }
        XCTAssertFalse(words.isEmpty)
        for screen: CGFloat in [375, 402, 440] {
            let room = screen - 2 * MB.Space.page
            let columns = max(1, floor((room + MB.Space.s) / (HireWorkersView.roleCardMinimum + MB.Space.s)))
            let text = (room - (columns - 1) * MB.Space.s) / columns - 2 * MB.Space.m
            for word in words {
                XCTAssertLessThanOrEqual(MBFont.width(word, size: MBTextRole.name.size, weight: MBTextRole.name.weight), text, "\(word) at \(screen)")
            }
        }
    }

    func testTheHirePageSaysWhatToTypeAndKeepsTheLogoOffTheBar() {
        XCTAssertEqual(HireWords.otherJob, "Another job")
        XCTAssertEqual(HireWords.otherJobHint, "Type the job, like gardener")
        XCTAssertGreaterThanOrEqual(HireWorkersView.titleAir, 12)
    }
}
