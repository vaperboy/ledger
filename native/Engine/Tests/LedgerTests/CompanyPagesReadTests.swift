import XCTest
import GameCore
import Countries
import Businesses
import Simulation

final class CompanyPagesReadTests: XCTestCase {
    func testAHeldLicenceSaysWhenItRenewsAndWhatThatCosts() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.applyForDocument(companyID: id, documentID: "alcohol_serving")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var docs = s.companies[i].value(CompanyKey.documents)
            docs["alcohol_serving"] = .object(["st": "ok", "ok": .number(Double(s.week))])
            s.companies[i].set(CompanyKey.documents, docs)
        }
        let bought = e.state.week
        let co = try XCTUnwrap(e.state.company(id))
        let country = World(state: e.state, data: e.data).country(co)
        let definition = try XCTUnwrap(Documents.definition("alcohol_serving", country: country, tables: e.data.catalog.tables))
        let form = try XCTUnwrap(e.documentForm(companyID: id, documentID: "alcohol_serving"))
        XCTAssertGreaterThan(definition.renewalCost, 0)
        XCTAssertEqual(form.renewsWeek, bought + 52)
        XCTAssertGreaterThan(form.renewalFee, 0)
        XCTAssertFalse(form.renewalDue)
    }

    func testAHeldLicenceIsValidUntilItsOwnDateAndSaysWhenThatIsClose() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        func hold(_ bought: Int, due: Double = 0) {
            e.update { s, _, _ in
                guard let i = s.companyIndex(id) else { return }
                var docs = s.companies[i].value(CompanyKey.documents)
                docs["alcohol_serving"] = .object(["st": "ok", "ok": .number(Double(bought)), "due": .number(due)])
                s.companies[i].set(CompanyKey.documents, docs)
                s.week = 60
            }
        }
        hold(20)
        var form = try XCTUnwrap(e.documentForm(companyID: id, documentID: "alcohol_serving"))
        XCTAssertEqual(form.validUntilWeek, 72)
        XCTAssertEqual(form.weeksValid, 12)
        XCTAssertFalse(form.renewalSoon)
        hold(15)
        form = try XCTUnwrap(e.documentForm(companyID: id, documentID: "alcohol_serving"))
        XCTAssertEqual(form.validUntilWeek, 67)
        XCTAssertTrue(form.renewalSoon)
        hold(8, due: 2)
        form = try XCTUnwrap(e.documentForm(companyID: id, documentID: "alcohol_serving"))
        XCTAssertTrue(form.renewalDue)
        XCTAssertEqual(form.validUntilWeek, 63, "an unpaid renewal lapses three weeks later")
        XCTAssertFalse(form.renewalSoon)
    }

    func testAnUnheldLicenceHasNoRenewalDate() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set(CompanyKey.documents, .object([:]))
        }
        let form = try XCTUnwrap(e.documentForm(companyID: id, documentID: "alcohol_serving"))
        XCTAssertNil(form.renewsWeek)
        XCTAssertFalse(form.renewalDue)
    }

    func testANewStoreIsStillBecomingKnownAndAnOldOneIsNot() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        XCTAssertTrue(e.settlingLocations(companyID: id).isEmpty)
        var opened = false
        for city in e.homeCountry.cities.map({ $0.id }) where !opened {
            guard let listing = e.locationListings(companyID: id, cityID: city).first else { continue }
            opened = e.openLocation(companyID: id, cityID: city, listing: listing) == .ok
        }
        XCTAssertTrue(opened)
        let branch = try XCTUnwrap(e.locationLines(companyID: id).last)
        e.update { s, _, _ in s.setBuildingDetail(branch.building, BuildingDetail.fitReady, .number(Double(s.week))) }
        let settling = e.settlingLocations(companyID: id)
        XCTAssertEqual(settling.count, 1)
        XCTAssertEqual(settling.first?.building, branch.building)
        XCTAssertLessThan(settling.first?.known ?? 1, 1)
        e.update { s, _, _ in s.setBuildingDetail(branch.building, BuildingDetail.fitReady, .number(Double(s.week - 80))) }
        XCTAssertTrue(e.settlingLocations(companyID: id).isEmpty)
    }
}
