import XCTest
import Finance
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class CompanyRegistrationTests: XCTestCase {
    private func newPlayer(_ country: String = "NO") throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: country, playerName: "Amara", seed: 9, story: .fresh)
    }

    private func register(_ e: inout GameEngine, _ trade: String = "cafe") throws -> Int {
        guard case .success(let id) = e.register(tradeID: trade, cityID: e.state.player.cityID, name: "Amara Café") else {
            XCTFail("\(e.state.homeCountryCode) \(trade): not registered")
            throw CocoaError(.featureUnsupported)
        }
        return id
    }

    private func finish(_ e: inout GameEngine, _ id: Int, label: String) throws {
        for _ in 0..<12 {
            let setUp = try XCTUnwrap(e.companySetUp(companyID: id))
            if setUp.offer != nil { XCTAssertTrue(e.takeStartLoan(companyID: id), label) }
            guard let step = setUp.steps.first(where: { $0.needed && !$0.done }) else { return }
            switch step.kind {
            case .place:
                if e.state.premises(ofBusiness: id).squareMetres <= 0 {
                    e.update { s, data, _ in
                        guard let co = s.company(id), let bd = data.catalog[co.type] else { return }
                        let listings = CompanySetup.listings(for: co, bd, World(state: s, data: data))
                        guard !listings.isEmpty else { return }
                        _ = CompanySetup.setPremises(&s, companyID: id, listing: listings[min(2, listings.count - 1)], data: data)
                    }
                } else {
                    e.update { s, data, _ in OpeningChecklist.applyPremisesPapers(&s, companyID: id, data: data) }
                }
            case .equipment:
                let equipment = try XCTUnwrap(step.equipmentID, label)
                e.update { s, data, _ in _ = CompanySetup.buyEquipment(&s, companyID: id, equipmentID: equipment, quantity: 1, data: data) }
            case .sell:
                let choice = try XCTUnwrap(e.salesItemChoices(companyID: id).first { !$0.isOffered && $0.reason == nil }, "\(label): nothing can be sold")
                _ = e.setItemOffered(companyID: id, itemID: choice.id, on: true)
            case .goods:
                XCTAssertTrue(e.orderOpeningStock(companyID: id), "\(label): stock \(step.cost) cash \(e.state.cash)")
            case .team:
                e.update { s, data, _ in
                    guard let co = s.company(id), let bd = data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd) else { return }
                    _ = CompanySetup.hireTeam(&s, companyID: id, needs: [need], data: data)
                }
            case .other:
                XCTFail("\(label): unexpected step \(step.id)")
                return
            }
        }
    }

    func testRegisteringPaysOnlyThePapersAndMakesAnEmptyCompany() throws {
        var e = try newPlayer()
        let cash = e.state.cash
        let quote = try XCTUnwrap(e.registrationQuote(tradeID: "cafe", cityID: e.state.player.cityID))
        XCTAssertEqual(quote.total, quote.applicationFee + quote.registrationFee, accuracy: 0.5)
        XCTAssertTrue(quote.papers.contains { $0.id == "food_registration" })
        XCTAssertFalse(quote.papers.contains { $0.id == "fire_safety" })
        XCTAssertTrue(quote.laterPapers.contains { $0.id == "fire_safety" })
        XCTAssertGreaterThan(quote.openingAbout, quote.total)
        let id = try register(&e)
        XCTAssertEqual(e.state.cash, cash - quote.total, accuracy: 1)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.status, .setup)
        XCTAssertEqual(co.shareCapital, 0)
        XCTAssertEqual(e.state.premises(ofBusiness: id).squareMetres, 0)
        XCTAssertTrue(e.salesItems(companyID: id).isEmpty)
        XCTAssertTrue(e.state.loans.isEmpty)
        XCTAssertTrue(e.state.equipmentRecords(of: id).object.isEmpty)
        XCTAssertEqual(StartGrant.amount(e.state), 0)
    }

    func testDaysPassBeforeOpeningWithNothingButBookkeepingAndTheCompanyWaitsForThePlayer() throws {
        var e = try newPlayer()
        let id = try register(&e)
        let cash = e.state.cash
        var moves: [String] = []
        Ledger.observer = { amount, _ in moves.append("\(amount) \(Ledger.cause ?? "-")") }
        for _ in 0..<60 { _ = e.nextDay() }
        Ledger.observer = nil
        XCTAssertTrue(moves.allSatisfy { $0.hasSuffix("Bookkeeping") }, "\(moves)")
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.status, .setup)
        XCTAssertGreaterThan(e.state.cash, cash - 1000)
        XCTAssertEqual(co.activity.total["rev"] ?? 0, 0)
    }

    func testTheCompanyDoesNotOpenByItselfAndOpensOnlyWhenEverythingIsDone() throws {
        var e = try newPlayer()
        let id = try register(&e)
        XCTAssertEqual(e.openDoors(companyID: id), .missing)
        try finish(&e, id, label: "NO cafe")
        for _ in 0..<15 { _ = e.nextDay() }
        XCTAssertEqual(e.state.company(id)?.status, .setup)
        XCTAssertEqual(try XCTUnwrap(e.companySetUp(companyID: id)).canOpen, true)
        let before = e.state.cash
        XCTAssertEqual(e.openDoors(companyID: id), .ok)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertGreaterThan(StartGrant.amount(e.state), 0)
        XCTAssertEqual(e.state.cash, before + StartGrant.amount(e.state), accuracy: 1)
        XCTAssertFalse(LifeStories.firstRunPending(e.state))
    }

    func testTheSecondCompanyGetsNoLoanOfferOrGrant() throws {
        var e = try newPlayer()
        let first = try register(&e)
        try finish(&e, first, label: "first")
        XCTAssertEqual(e.openDoors(companyID: first), .ok)
        e.update { s, _, _ in s.cash += 2_000_000 }
        let second = try register(&e, "barber")
        let setUp = try XCTUnwrap(e.companySetUp(companyID: second))
        XCTAssertFalse(setUp.guided)
        XCTAssertNil(setUp.offer)
        XCTAssertNil(setUp.grant)
    }

    func testEveryStarterTradeInEveryCountryCanBeRegisteredSetUpAndOpened() throws {
        var checked = 0
        for country in GameEngine.countriesBySize() {
            for trade in TradeUnlocks.starterIDs {
                var e = try newPlayer(country.code)
                guard let bd = e.data.catalog[trade], SpecialFamilies.isStartable(bd), CompanySetup.banReason(trade, country: e.homeCountry) == nil else { continue }
                let label = "\(country.code) \(trade)"
                let id = try register(&e, trade)
                try finish(&e, id, label: label)
                let picked = e.salesItems(companyID: id).map(\.name)
                XCTAssertEqual(e.openDoors(companyID: id), .ok, "\(label): \(e.companySetUp(companyID: id)?.steps.filter { $0.needed && !$0.done }.map(\.id) ?? []) cash \(e.state.cash)")
                XCTAssertGreaterThanOrEqual(e.state.cash, 0, label)
                XCTAssertEqual(e.salesItems(companyID: id).map(\.name), picked, "\(label): what was picked stays on sale")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 100)
    }

    func testAnOldSaveWithTheFoundingStillPendingGoesOn() throws {
        var e = try newPlayer()
        XCTAssertTrue(LifeStories.firstRunPending(e.state))
        let data = try JSONEncoder().encode(e.state)
        let loaded = try JSONDecoder().decode(GameState.self, from: data)
        e.update { s, _, _ in s = loaded }
        _ = try register(&e)
        XCTAssertFalse(LifeStories.firstRunPending(e.state))
    }

    func testTheGuideFollowsTheSetUpStepsUntilTheDoorsOpen() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Amara", seed: 9, story: .fresh, tutorial: true)
        let id = try register(&e)
        XCTAssertEqual(e.tutorialStep, .findPlace)
        try finish(&e, id, label: "guided")
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .openDoors)
        XCTAssertEqual(e.openDoors(companyID: id), .ok)
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testAnEmptyCompanyRaisesNoSupplyWarnings() throws {
        var e = try newPlayer()
        let id = try register(&e)
        XCTAssertEqual(e.supplyOutlook(companyID: id)?.lines.count, 0)
        XCTAssertTrue(e.supplyAlerts().isEmpty, "\(e.supplyAlerts().flatMap(\.short).map(\.name))")
        let choice = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.reason == nil })
        _ = e.setItemOffered(companyID: id, itemID: choice.id, on: true)
        XCTAssertGreaterThan(e.supplyOutlook(companyID: id)?.lines.count ?? 0, 0)
    }

    func testThePlayerAwaitsTheFirstOpeningUntilTheDoorsOpen() throws {
        var e = try newPlayer()
        XCTAssertFalse(e.awaitsFirstOpening)
        let id = try register(&e)
        XCTAssertTrue(e.awaitsFirstOpening)
        try finish(&e, id, label: "NO cafe")
        XCTAssertEqual(e.openDoors(companyID: id), .ok)
        XCTAssertFalse(e.awaitsFirstOpening)
    }

    func testTheReminderNamesOnlyWhatIsMissingAndItsNextStep() throws {
        var e = try newPlayer()
        let id = try register(&e)
        let first = try XCTUnwrap(e.suggestions(limit: 8).first { $0.id == "setup\(id)" })
        XCTAssertFalse(first.detail.contains("documents"), first.detail)
        XCTAssertTrue(first.detail.contains("a place"), first.detail)
        XCTAssertEqual(first.actionLabel, "Find a place")
        try finish(&e, id, label: "NO cafe")
        let ready = try XCTUnwrap(e.suggestions(limit: 8).first { $0.id == "setup\(id)" })
        XCTAssertEqual(ready.actionLabel, "Open the doors")
    }
}
