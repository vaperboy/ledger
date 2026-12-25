import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class SharedRentTests: XCTestCase {
    private func game() throws -> GameEngine { try BuildTestSupport.engine(seed: 11, cash: 2_000_000_000) }

    private func balanced(_ e: GameEngine, _ what: String) { XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(what): \(Ledger.gaps(e.state))") }

    private func line(_ amount: Double = 1_000, key: String = "city:NO.x", covered: Bool = false) -> SharedRentLine {
        SharedRentLine(key: key, kind: "city", label: "Storgata 1", amount: amount, covered: covered)
    }

    private func monthEnds(_ e: inout GameEngine, days: Int) -> Int {
        var count = 0
        for _ in 0..<days {
            _ = e.nextDay()
            count = e.sharedRentReports.count
        }
        return count
    }

    private func untilRent(_ e: inout GameEngine) {
        for _ in 0..<60 where e.sharedRentReports.isEmpty { _ = e.nextDay() }
    }

    private func rentStatements(_ e: GameEngine) -> [StatementLine] { e.state.statement.filter { $0.label == "Rent" } }

    func testAHundredGameDaysPayAtEveryMonthEndAndBooksBalance() throws {
        var e = try game()
        e.applySharedRentDue([line(covered: true)])
        XCTAssertEqual(monthEnds(&e, days: 100), 3)
        XCTAssertEqual(e.sharedRentReports.map(\.booked), [0, 1_000, 1_000])
        XCTAssertEqual(rentStatements(e).map(\.amount), [-1_000, -1_000])
        XCTAssertEqual(e.state.sharedRentHeld, 2_000, accuracy: 0.01)
        XCTAssertEqual(Set(e.sharedRentReports.map(\.month)).count, 3)
        balanced(e, "hundred days")
    }

    func testAPlayerWhoDoesNotPressPaysNothing() throws {
        var e = try game()
        let cash = e.state.cash
        e.applySharedRentDue([line()])
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertTrue(e.sharedRentReports.isEmpty)
        XCTAssertTrue(rentStatements(e).isEmpty)
    }

    func testAPlayerWithNoSharedPlaceKeepsNothingInTheSave() throws {
        var e = try game()
        for _ in 0..<70 { _ = e.nextDay() }
        XCTAssertNil(e.state.rest["sharedRent"])
    }

    func testTheServersAnswerIsNeverBookedTwice() throws {
        var e = try game()
        e.applySharedRentDue([line()])
        untilRent(&e)
        let month = try XCTUnwrap(e.sharedRentReports.first).month
        let cash = e.state.cash
        e.settleSharedRent(month: month, paid: [SharedRentPaid(key: "city:NO.x", paid: 1_000)])
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), -1_000, accuracy: 0.01)
        XCTAssertEqual(e.state.sharedRentHeld, 0)
        e.settleSharedRent(month: month, paid: [])
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        balanced(e, "same amount")
    }

    func testAChargeTheServerRefusesIsGivenBack() throws {
        var e = try game()
        e.applySharedRentDue([line()])
        untilRent(&e)
        let month = try XCTUnwrap(e.sharedRentReports.first).month
        let cash = e.state.cash
        e.settleSharedRent(month: month, paid: [])
        XCTAssertEqual(e.state.cash, cash + 1_000, accuracy: 0.01)
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), 0, accuracy: 0.01)
        balanced(e, "refused")
    }

    func testADifferentServerAmountBooksOnlyTheDifference() throws {
        var e = try game()
        e.applySharedRentDue([line()])
        untilRent(&e)
        let month = try XCTUnwrap(e.sharedRentReports.first).month
        let cash = e.state.cash
        e.settleSharedRent(month: month, paid: [SharedRentPaid(key: "city:NO.x", paid: 2_500), SharedRentPaid(key: "lease:new", paid: 100)])
        XCTAssertEqual(e.state.cash, cash - 1_600, accuracy: 0.01)
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), -2_600, accuracy: 0.01)
        balanced(e, "different")
    }

    func testRentWaitingForTheServerStaysInTheAccountClaim() throws {
        var e = try game()
        e.applySharedRentDue([line()])
        untilRent(&e)
        let snapshot = try XCTUnwrap(e.accountSnapshot())
        XCTAssertEqual(snapshot.cash, e.state.cash + 1_000, accuracy: 0.01)
    }

    func testAnOldSaveHasNoSharedRentAndARecordComesBack() throws {
        var e = try game()
        XCTAssertTrue(e.state.rest[SharedRent.key]?.isNull ?? true)
        XCTAssertEqual(e.state.sharedRentRecord, SharedRentRecord())
        e.applySharedRentDue([line()])
        let data = try JSONEncoder().encode(e.state)
        XCTAssertEqual(try JSONDecoder().decode(GameState.self, from: data).sharedRentRecord.lines, [line()])
        e.applySharedRentDue([])
        XCTAssertTrue(e.state.rest[SharedRent.key]?.isNull ?? true)
    }

    func testAHomeLetToAPlayerHasNoGameDateAndShowsWhatArrived() throws {
        var e = try game()
        let country = e.homeCountry.code
        let city = try XCTUnwrap(e.homeCities(countryCode: country).first)
        let offer = try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == .studio })
        _ = try e.buyHome(offerID: offer.id).get()
        let house = try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == .house })
        let key = try e.buyHome(offerID: house.id).get()
        let home = try XCTUnwrap(e.home(key))
        let id = try XCTUnwrap(home.buildingRef?.id)
        var row = HomeLeaseRow(id: "l", tenant: false, buildingID: id, design: home.designID, countryCode: home.countryCode, city: "x", district: "Centre", title: "Pine Lane",
                               monthlyRent: 900, termMonths: 12, periodsPaid: 2, missed: 0, arrears: 0, active: true, otherName: "Sam", evictable: false)
        row.arrived = 1_800
        row.arrivedAt = 1_798_000_000
        e.applyHomeLeases([row])
        XCTAssertFalse(e.marketLeases().contains { !$0.iAmTenant && $0.nextRentDueInDays > 10_000 })
        XCTAssertEqual(e.homeLettingsToPlayers().first?.arrived, 1_800)
        balanced(e, "let")
    }
}
