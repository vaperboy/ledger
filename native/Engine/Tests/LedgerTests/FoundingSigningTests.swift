import XCTest
import GameCore
import Countries

import Finance
@testable import Simulation
@testable import Businesses

final class FoundingSigningTests: XCTestCase {
    private func later() throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 9, story: .loan)
    }

    func testWhatIsPaidNowIsEverythingListedExceptWhatStaysInTheAccount() throws {
        let e = try later()
        let city: String = e.state.player.cityID
        var checked = 0
        var withExtras = 0
        for row in e.tradePickerRows() where row.blocked == nil && row.startUpCost != nil {
            guard let size = e.openingSize(tradeID: row.tradeID, cityID: city),
                  let plan = e.newCompanyPlan(tradeID: row.tradeID, cityID: city, size: size, choices: SetupChoices(optionalEquipment: true)),
                  plan.firstRun == nil, plan.shortfall <= 0, plan.available - plan.personalReserve - plan.registrationAndCapital >= plan.neededNow else { continue }
            checked += 1
            if plan.lines.contains(where: { $0.id == "optEq" }) { withExtras += 1 }
            XCTAssertEqual(plan.payNow, plan.price - plan.keptBack, accuracy: 0.5, row.tradeID)
        }
        XCTAssertGreaterThan(checked, 0)
        XCTAssertGreaterThan(withExtras, 0)
    }

    func testAFreePaperIsSentWithTheFoundingSignature() throws {
        let base = try later()
        let city: String = base.state.player.cityID
        var tried = 0
        for row in base.tradePickerRows() where row.blocked == nil && row.startUpCost != nil && tried < 2 {
            var e = base
            guard let size = e.openingSize(tradeID: row.tradeID, cityID: city) else { continue }
            let papers = e.signedPapers(tradeID: row.tradeID, cityID: city, size: size)
            if papers.isEmpty { continue }
            guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: row.tradeID, cityID: city, size: size, name: "Test", pick: nil) else { continue }
            tried += 1
            for paper in papers {
                XCTAssertEqual(e.documentForm(companyID: out.companyID, documentID: paper.id)?.status, "ok", "\(row.tradeID) \(paper.id)")
            }
        }
        XCTAssertGreaterThan(tried, 0)
    }
}

final class FoundingNameWordsTests: XCTestCase {
    func testOnlyBuildingFirmsGetABuildingWordInTheirName() throws {
        let data = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1, story: .loan).data
        for code in ["UK", "DE", "FR", "NO", "US", "AU", "IT", "DK", "FI", "ES"] {
            let country = try XCTUnwrap(data.countries[code])
            for family in ["venue", "retail", "prod", "svc", "logi"] {
                for seed in 0..<200 {
                    var random = DeterministicRandom(seed: seed)
                    let name = CompanySetup.generateName(country: country, family: family, &random)
                    let words = name.split(separator: " ").map(String.init)
                    XCTAssertTrue(words.allSatisfy { !NameWords.buildingWords.contains($0) }, "\(code) \(family) \(name)")
                }
            }
        }
    }
}

final class FoundingSmallerStartTests: XCTestCase {
    func testStartSmallerSaysWhichSizeItMeans() throws {
        for trade in ["cafe", "bakery", "restaurant", "gym", "barber"] {
            let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 4, story: .loan)
            let cityID = e.state.player.cityID
            guard let size = e.openingSize(tradeID: trade, cityID: cityID),
                  let plan = e.newCompanyPlan(tradeID: trade, cityID: cityID, size: size) else { continue }
            for a in plan.alternatives where a.id == "smaller" {
                XCTAssertNotNil(a.size, trade)
                XCTAssertLessThan(a.size ?? size, size, trade)
            }
        }
    }
}

final class FranchiseNeedTests: XCTestCase {
    func testOneTotalUnderABrandCoversEveryLineAndTheShortfallUsesIt() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .loan)
        let city: String = e.state.player.cityID
        var checked = 0
        var covered = 0
        for brand in e.franchiseBrands() where checked < 3 {
            var trial = e
            guard trial.applyToFranchiseBrand(brand.id) == .ok else { continue }
            trial.signFranchiseTerms(brand.id, terms: FranchiseBrands.Terms(fee: trial.franchiseEntryFee(brand), royalty: brand.royalty, marketing: brand.marketingFund, cover: 1, rent: 0, vehicles: 0, building: 0, brandID: brand.id))
            guard let fp = trial.franchiseStartPlan(brandID: brand.id, cityID: city) else { continue }
            checked += 1
            let need = trial.franchiseNeed(brandID: brand.id, cityID: city, plan: fp.plan, fee: fp.fee)
            XCTAssertEqual(need.total, need.setup + need.fee + need.surprises + need.registering, accuracy: 0.5)
            XCTAssertEqual(need.setup + need.registering, fp.plan.total + fp.plan.estimate.shareCapital, accuracy: 0.5)
            XCTAssertEqual(need.missing(usable: need.total - 1000), 1000, accuracy: 0.5)
            XCTAssertEqual(need.missing(usable: need.total), 0)
            if need.cover > 0 { covered += 1 }
        }
        XCTAssertGreaterThan(checked, 0)
        XCTAssertGreaterThan(covered, 0)
    }
}
