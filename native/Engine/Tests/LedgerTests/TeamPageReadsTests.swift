import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class TeamPageReadsTests: XCTestCase {
    private func cafe(_ e: inout GameEngine) throws -> Int {
        e.update { s, _, _ in Ledger.move(&s, 800_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("could not start") }
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.companies[i].status = .open
            s[staffAt: i] = [
                StaffMember(raw: ["id": 9001, "role": "waiter", "wage": 30000, "w0": 0]),
                StaffMember(raw: ["id": 9002, "role": "barista", "wage": 31000, "w0": 0]),
                StaffMember(raw: ["id": 9003, "role": "barista", "wage": 32000, "w0": 0]),
            ]
            for (pid, role, skill) in [(9001, "waiter", 20.0), (9002, "barista", 45.0), (9003, "barista", 90.0)] {
                s.people[pid] = Person(raw: ["id": .number(Double(pid)), "name": .string("Worker \(pid)"), "age": 30, "role": .string(role), "skill": .number(skill), "hired": .number(Double(id))])
            }
            s.companies[i].set("mood", 50)
        }
        return id
    }

    func testLayoffEffectIsWhatLayingOffDoes() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7)
        let id = try cafe(&e)
        let effect = e.layoffEffect(companyID: id, count: 2)
        XCTAssertEqual(effect.people.map(\.id), [9001, 9002])
        XCTAssertEqual(effect.savesPerMonth, e.layoffPreview(companyID: id, count: 2).savesPerMonth, accuracy: 0.01)
        XCTAssertEqual(effect.severance, e.layoffPreview(companyID: id, count: 2).severance, accuracy: 0.01)
        XCTAssertEqual(effect.moodDrop, 6)
        XCTAssertGreaterThanOrEqual(effect.placesShort, e.layoffEffect(companyID: id, count: 1).placesShort)
        let gone = e.layOffStaff(companyID: id, count: 2)
        XCTAssertEqual(gone, effect.people.map(\.id))
        XCTAssertEqual(e.state.company(id)!.num("mood"), 50 - effect.moodDrop, accuracy: 0.01)
    }

    func testPerksPreviewMatchesWhatSavingGivesAndChangesNothing() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7)
        let id = try cafe(&e)
        XCTAssertEqual(e.staffPerksPreview(companyID: id, on: []), StaffPerksPreview())
        let preview = e.staffPerksPreview(companyID: id, on: ["health", "lunch"])
        XCTAssertFalse(e.staffPerkIsOn(companyID: id, perk: "health"))
        XCTAssertEqual(preview.quitChange, 0.93 * 0.94 - 1, accuracy: 0.0001)
        XCTAssertEqual(preview.askChange, -0.04 * 0.55, accuracy: 0.0001)
        _ = e.toggleStaffPerk(companyID: id, perk: "health")
        _ = e.toggleStaffPerk(companyID: id, perk: "lunch")
        XCTAssertEqual(preview.monthly, e.staffPerksMonthlyTotal(companyID: id), accuracy: 0.01)
    }

    func testSkillStarsAndBandComeFromTheSameSteps() {
        let expected: [(Double, Int, String)] = [(0, 1, "Entry level"), (28, 2, "Developing"), (45, 3, "Capable"), (65, 4, "Strong"), (80, 5, "Outstanding")]
        for (value, stars, band) in expected {
            XCTAssertEqual(StaffProfile.stars(value), stars)
            XCTAssertEqual(StaffProfile.band(value), band)
        }
    }

    func testAWeekRecordsTheHoursEachPersonWorked() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7)
        let id = try cafe(&e)
        XCTAssertNil(e.workerProfile(companyID: id, employeeID: 9003)?.lastWeekHours)
        for _ in 0..<8 { _ = e.nextDay() }
        let worked = try XCTUnwrap(e.workerProfile(companyID: id, employeeID: 9003)?.lastWeekHours)
        XCTAssertGreaterThanOrEqual(worked, 0)
        XCTAssertLessThan(worked, 120)
        XCTAssertEqual(e.workerProfile(companyID: id, employeeID: 9003)?.skillStars, 5)
    }
}
