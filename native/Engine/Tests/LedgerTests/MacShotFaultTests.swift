import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class MacShotFaultTests: XCTestCase {
    func testFaceNamesAreNeverASkinColourOrANumber() {
        let skins: [String] = GoldCosmetics.all.filter { $0.item.kind == .skin }.map { $0.item.title.lowercased() }
        let faces = GoldCosmetics.all.filter { $0.item.id.hasPrefix("face.1") && $0.item.id.count == 8 }
        XCTAssertEqual(faces.count, 24)
        for face in faces {
            let title: String = face.item.title.lowercased()
            XCTAssertNil(title.rangeOfCharacter(from: .decimalDigits), "\(face.item.id) is called \(face.item.title)")
            XCTAssertFalse(skins.contains { title.contains($0) }, "\(face.item.id) is called \(face.item.title)")
        }
        XCTAssertEqual(Set(faces.map { $0.item.title }).count, faces.count)
    }
}

extension MacShotFaultTests {
    private static let tradeFamilies: Set<String> = ["venue", "retail", "prod", "project"]
    private static let careAndCraft: Set<String> = ["barber", "pets", "physio", "dental", "vet", "optician", "carrepair", "laundry", "cleaning", "carclean", "handy", "moving", "photo", "tutor", "drivsk"]
    private static let consulting: Set<String> = ["conseil", "partners", "partner", "consulting", "advisory", "advisors", "associates", "asociados", "consultores", "consultoria", "advies", "rådgivning", "beratung"]

    func testAFoodShopFitnessCraftOrCareNameNeverSoundsLikeAConsultancy() throws {
        var bad: [String] = []
        for country in ["NO", "SE", "PL", "LT", "DE", "UK", "FR", "ES", "NL", "US", "CA", "AU", "JP", "KR", "BR", "CH", "MX", "AE", "IT", "DK", "FI", "IE", "SG"] {
            let e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .loan)
            let home = e.homeCountry
            for trade in e.data.catalog.all where Self.tradeFamilies.contains(trade.family) && trade.id != "engcons" || Self.careAndCraft.contains(trade.id) {
                var r = DeterministicRandom(seed: 41)
                for _ in 0..<60 {
                    let name: String = CompanySetup.generateName(country: home, family: trade.family, trade: trade.id, &r)
                    if name.lowercased().split(separator: " ").contains(where: { Self.consulting.contains(String($0)) }) { bad.append("\(country) \(trade.id) \(name)"); break }
                }
            }
        }
        XCTAssertTrue(bad.isEmpty, "\(bad.count): \(bad.prefix(8))")
    }

    func testACafeSoundsLikeACafeAndSoDoesTheCompanyFounded() throws {
        for (country, word) in [("FR", "Café"), ("UK", "Café"), ("NO", "Kafé"), ("DE", "Café")] {
            var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
            let city: String = e.state.player.cityID
            guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: nil, name: nil, pick: nil) else { return XCTFail(country) }
            let name: String = try XCTUnwrap(e.state.companies.first { $0.id == out.companyID }).name
            XCTAssertTrue(name.split(separator: " ").contains(Substring(word)), "\(country): \(name)")
        }
    }

    func testASavedCompanyKeepsItsName() throws {
        var e = try GameEngine.newTestGame(countryCode: "FR", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        guard case .success = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: nil, name: "Royaleau Conseil", pick: nil) else { return XCTFail("not founded") }
        let data: Data = try JSONEncoder().encode(e.state)
        let back: GameState = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(back.companies.first?.name, "Royaleau Conseil")
    }
}

extension MacShotFaultTests {
    func testOneFormatterPerCountryForWholeNumbersAndRatings() {
        XCTAssertEqual(NumberStyle.english.whole(1586), "1,586")
        XCTAssertEqual(NumberStyle.english.rating(3.1), "3.1")
        XCTAssertEqual(NumberStyle.continental.whole(1586), "1\u{00A0}586")
        XCTAssertEqual(NumberStyle.continental.rating(3.1), "3,1")
        XCTAssertEqual(1586.formatted(.number.locale(NumberStyle.english.locale)), "1,586")
    }
}

extension MacShotFaultTests {
    func testAnOpenCafeMissesOnlyExtrasUntilSomethingItNeedsIsGone() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: nil, name: nil, pick: nil) else { return XCTFail("not founded") }
        let gaps: CompanyGaps = e.companyGaps(companyID: out.companyID)
        XCTAssertEqual(gaps.requiredLicences, [])
        XCTAssertEqual(gaps.requiredEquipment, [])
        XCTAssertFalse(gaps.extraLicences.isEmpty, "the beer and wine papers are extras")
        XCTAssertTrue(e.licences(companyID: out.companyID).allSatisfy { !$0.required })
        let needs = e.equipmentNeeds(companyID: out.companyID)
        XCTAssertEqual(needs.first { $0.equipmentID == "grind" }?.essential, false)
        XCTAssertEqual(needs.first { $0.equipmentID == "esp" }?.essential, true)
        e.update { s, _, _ in
            if let id = s.companies.first?.id { s.setEquipmentRecords(.object([:]), for: id); s.setEquipmentUnits(.object([:]), for: id) }
        }
        XCTAssertFalse(e.companyGaps(companyID: out.companyID).requiredEquipment.isEmpty)
    }
}

extension MacShotFaultTests {
    func testWhenPeopleWereTurnedAwayNoSentenceSaysThereIsRoom() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: nil, name: nil, pick: nil) else { return XCTFail("not founded") }
        var seen = 0
        for _ in 0..<40 {
            _ = e.nextDay()
            let co = try XCTUnwrap(e.state.companies.first { $0.id == out.companyID })
            let hours: CustomerHours? = e.customerHours(companyID: co.id)
            let away: Int = hours?.turnedAway ?? 0
            let empty: Int = hours?.soldOut ?? 0
            guard away > 0 || empty > 0 else { continue }
            seen += 1
            let limit: SalesLimit = e.salesLimit(co)
            XCTAssertFalse(limit.text.contains("Room for more"), limit.text)
            if limit.kind != .capacity && limit.kind != .stopped {
                let count: String = NumberStyle.home.whole(away > 0 ? away : empty)
                XCTAssertTrue(limit.text.hasPrefix(count + " "), "\(limit.text) but the hours say \(away) turned away and \(empty) sold out")
            }
            XCTAssertFalse(e.insights(for: co).contains { $0.text.contains("Room for more") })
        }
        XCTAssertGreaterThan(seen, 0, "no day turned anyone away, so nothing was checked")
    }

}

extension MacShotFaultTests {
    func testTheGroupAndTeamPayFiguresAreTheSameTwoNumbers() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .heir)
        let overview: TeamOverview = e.teamOverview()
        let figures: PayFigures = e.payFigures(overview)
        let pay: Double = overview.companies.reduce(0) { $0 + $1.monthlyWages } + overview.members.reduce(0) { $0 + $1.monthlyWage }
        let inAll: Double = e.state.companies.reduce(0) { $0 + (e.teamMetrics(companyID: $1.id)?.totalMonthlyCost ?? 0) }
        XCTAssertEqual(figures.pay, pay, accuracy: 0.5)
        XCTAssertEqual(figures.withEmployerCosts, inAll, accuracy: 0.5)
        if figures.pay > 0 { XCTAssertGreaterThan(figures.withEmployerCosts, figures.pay) }
        _ = e.nextDay()
        XCTAssertFalse(e.financeOverview().upcoming.contains { $0.title.hasPrefix("Payroll ·") })
    }
}

extension MacShotFaultTests {
    func testAPerkWithNobodyToGetItSaysWhatEachPersonWillCost() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: nil, name: nil, pick: nil) else { return XCTFail("not founded") }
        for perk in e.staffPerkOptions {
            let start: StaffPerkStart = try XCTUnwrap(e.staffPerkStart(companyID: out.companyID, perk: perk.id))
            XCTAssertEqual(start.coveredPeople, 0, perk.id)
            XCTAssertGreaterThan(start.monthlyPerPerson, 0, perk.id)
            XCTAssertEqual(start.onlyManagersAndLeads, perk.id == "car")
        }
    }
}

extension MacShotFaultTests {
    func testTheCompanySentenceCountsTheSamePeopleAsTheHoursCardOnASoldOutDay() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: nil, name: nil, pick: nil) else { return XCTFail("not founded") }
        for _ in 0..<10 { _ = e.nextDay() }
        XCTAssertNotNil(e.customerHours(companyID: out.companyID))
        for (waiting, soldOut) in [(10, 4), (5, 5)] {
            e.update { s, _, _ in Self.forceLastDay(&s, companyID: out.companyID, waiting: waiting, soldOut: soldOut) }
            let co = try XCTUnwrap(e.state.companies.first { $0.id == out.companyID })
            let hours: CustomerHours = try XCTUnwrap(e.customerHours(companyID: co.id))
            XCTAssertEqual(hours.turnedAway, waiting - soldOut)
            XCTAssertEqual(hours.soldOut, soldOut)
            let limit: SalesLimit = e.salesLimit(co)
            guard limit.kind != .capacity, limit.kind != .stopped else { continue }
            let count: Int = waiting > soldOut ? waiting - soldOut : soldOut
            XCTAssertTrue(limit.text.hasPrefix("\(count) "), "\(waiting) waiting, \(soldOut) sold out: \(limit.text)")
            XCTAssertTrue(limit.text.contains("stock"), limit.text)
        }
    }

    private static func forceLastDay(_ s: inout GameState, companyID: Int, waiting: Int, soldOut: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        var stamp: Int = s.week * 7 + s.day
        while stamp >= 0 {
            let cycle = GameCalendar.cycle(companyID: companyID, week: stamp / 7, day: stamp % 7)
            for key in [CompanyKey.dayLog, CompanyKey.lastDayLog] {
                var log = s.companies[i].value(key)
                var days = log["days"]
                var row = days[String(stamp % 7)]
                guard !log["w"].isNull, log["w"].int == cycle, !row.isNull, !row["x"].isNull else { continue }
                row["x"] = .number(Double(waiting))
                row["so"] = .number(Double(soldOut))
                days[String(stamp % 7)] = row
                log["days"] = days
                s.companies[i].set(key, log)
                return
            }
            stamp -= 1
        }
    }
}
