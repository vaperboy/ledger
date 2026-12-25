import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
import Production
@testable import Simulation

final class SupplierProfileTests: XCTestCase {
    override func tearDown() { SeasonStartForTests.usual() }

    private func fires(_ fact: SupplierFunFact, _ i: SupplierFactInputs) -> Bool { fact.line(i) != nil }

    func testBiggestClientFactNeedsABiggestClient() {
        var i = SupplierFactInputs()
        XCTAssertFalse(fires(.biggestClientInCity, i))
        i.biggestClientTrade = "Cafe"; i.biggestClientCity = "Oslo"
        XCTAssertEqual(SupplierFunFact.biggestClientInCity.line(i), "Supplies the biggest cafe in Oslo.")
    }

    func testNeverMissedFactNeedsADeliveryAndAStreak() {
        var i = SupplierFactInputs()
        i.missFreeWeeks = 10
        XCTAssertFalse(fires(.neverMissedADelivery, i))
        i.hasDelivered = true
        XCTAssertEqual(SupplierFunFact.neverMissedADelivery.line(i), "Never missed a delivery in 10 weeks.")
        i.missFreeWeeks = SupplierRules.factMinimumWeeks - 1
        XCTAssertFalse(fires(.neverMissedADelivery, i))
    }

    func testCheapestFactNeedsALongEnoughStreak() {
        var i = SupplierFactInputs(goodName: "Marketing", countryName: "Norway")
        i.cheapestWeeks = SupplierRules.factMinimumWeeks - 1
        XCTAssertFalse(fires(.cheapestInTheCountry, i))
        i.cheapestWeeks = 9
        XCTAssertEqual(SupplierFunFact.cheapestInTheCountry.line(i), "Cheapest marketing in Norway for 9 weeks.")
    }

    func testOldestFactNeedsRivalsAndAnEarlierFoundingWeek() {
        var i = SupplierFactInputs(goodName: "Legal", countryName: "Norway", foundedWeek: 3)
        XCTAssertFalse(fires(.oldestInTheCountry, i))
        i.rivalFoundedWeeks = [3, 8]
        XCTAssertFalse(fires(.oldestInTheCountry, i))
        i.rivalFoundedWeeks = [4, 8]
        XCTAssertTrue(fires(.oldestInTheCountry, i))
    }

    func testMostClientsFactNeedsToBeatEveryRival() {
        var i = SupplierFactInputs(goodName: "Legal", countryName: "Norway", clients: 4)
        XCTAssertFalse(fires(.mostClients, i))
        i.rivalClients = [4, 1]
        XCTAssertFalse(fires(.mostClients, i))
        i.rivalClients = [3, 1]
        XCTAssertTrue(fires(.mostClients, i))
        i.clients = 1; i.rivalClients = [0]
        XCTAssertFalse(fires(.mostClients, i))
    }

    func testHighestQualityFactNeedsToBeatEveryRival() {
        var i = SupplierFactInputs(goodName: "Legal", countryName: "Norway", quality: 0.8)
        XCTAssertFalse(fires(.highestQuality, i))
        i.rivalQualities = [0.8]
        XCTAssertFalse(fires(.highestQuality, i))
        i.rivalQualities = [0.7, 0.5]
        XCTAssertTrue(fires(.highestQuality, i))
    }

    func testReviewFactNeedsEnoughReviewsAndAHighRating() {
        var i = SupplierFactInputs(rating: 4.6, reviewCount: 2)
        XCTAssertFalse(fires(.wellReviewed, i))
        i.reviewCount = 40
        XCTAssertEqual(SupplierFunFact.wellReviewed.line(i), "Rated 4.6 stars from 40 reviews.")
        i.rating = 4.0
        XCTAssertFalse(fires(.wellReviewed, i))
    }

    func testCheaperThanGovernmentFactNeedsALowerPrice() {
        var i = SupplierFactInputs(price: 80, governmentPrice: 100)
        XCTAssertEqual(SupplierFunFact.cheaperThanGovernment.line(i), "20% cheaper than Government imports.")
        i.price = 100
        XCTAssertFalse(fires(.cheaperThanGovernment, i))
        i.price = 80; i.governmentPrice = nil
        XCTAssertFalse(fires(.cheaperThanGovernment, i))
    }

    func testOpenForYearsFactNeedsAFullYear() {
        var i = SupplierFactInputs(week: 51, foundedWeek: 0)
        XCTAssertFalse(fires(.openForYears, i))
        i.week = 110
        XCTAssertEqual(SupplierFunFact.openForYears.line(i), "Open for 2 years.")
    }

    func testBigTeamFactNeedsEnoughStaff() {
        var i = SupplierFactInputs(staff: SupplierRules.factMinimumTeam - 1)
        XCTAssertFalse(fires(.bigTeam, i))
        i.staff = 12
        XCTAssertEqual(SupplierFunFact.bigTeam.line(i), "A team of 12 people.")
    }

    func testLocationsFactNeedsMoreThanOneLocation() {
        var i = SupplierFactInputs(locations: 1)
        XCTAssertFalse(fires(.severalLocations, i))
        i.locations = 3
        XCTAssertEqual(SupplierFunFact.severalLocations.line(i), "Runs 3 locations.")
    }

    func testUnitsDeliveredFactNeedsEnoughUnits() {
        var i = SupplierFactInputs(goodName: "Accounting", unitsDelivered: SupplierRules.factMinimumUnits - 1)
        XCTAssertFalse(fires(.manyUnitsDelivered, i))
        i.unitsDelivered = 250
        XCTAssertEqual(SupplierFunFact.manyUnitsDelivered.line(i), "Has delivered 250 units of accounting so far.")
    }

    func testClientCountFactNeedsEnoughClients() {
        var i = SupplierFactInputs(clients: SupplierRules.factMinimumClients - 1)
        XCTAssertFalse(fires(.severalClients, i))
        i.clients = 5
        XCTAssertEqual(SupplierFunFact.severalClients.line(i), "Supplies 5 companies.")
    }

    func testNoFactFiresOnAnEmptyHistory() {
        XCTAssertTrue(SupplierFunFact.lines(SupplierFactInputs(locations: 1)).isEmpty)
        XCTAssertEqual(SupplierFunFact.allCases.count, 13)
    }

    private func game(_ trades: [String]) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        var ids: [Int] = []
        for trade in trades {
            let id = ScenarioTests.start(&e, trade)
            _ = e.openCompany(companyID: id)
            e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            ids.append(id)
        }
        return (e, ids)
    }

    private func sign(_ e: inout GameEngine, client: Int, seller: Int, good: String) throws {
        e.startSuppliedFresh(companyID: client)
        guard case .signed = e.supplierChoose(companyID: client, good: GoodID(rawValue: good), sellerID: "co:\(seller)") else { throw SetupFailure("not signed") }
    }

    func testTheProfileCarriesTheBackdropAndLogoTheOwnerPicked() throws {
        SeasonStartForTests.runningNow()
        var (e, ids) = try game(["mktg", "cafe"])
        XCTAssertEqual(e.supplierProfile(sellerID: "co:\(ids[0])")?.backdropID, e.companyBackdrop(companyID: ids[0]))
        let backdrop = (SeasonRewards.all + GoldCosmetics.all.map(\.item)).first { $0.kind == .backdrop && $0.fitsCompany }?.id ?? ""
        XCTAssertFalse(backdrop.isEmpty)
        XCTAssertFalse(e.setCompanyBackdrop(companyID: ids[0], id: backdrop).isRefused)
        let profile = try XCTUnwrap(e.supplierProfile(sellerID: "co:\(ids[0])"))
        XCTAssertEqual(profile.backdropID, backdrop)
        XCTAssertEqual(profile.logoID, e.companyLogoID(companyID: ids[0]))
        XCTAssertEqual(profile.name, e.state.company(ids[0])?.name)
        XCTAssertEqual(profile.source, .ownCompany)
        XCTAssertEqual(profile.companyID, ids[0])
        XCTAssertEqual(profile.ownerName, e.state.player.name)
        XCTAssertFalse(profile.establishedDate.isEmpty)
        XCTAssertEqual(profile.milestones.first?.title, "Opened")
    }

    func testGovernmentHasNoBackdropAndNoStory() throws {
        let (e, _) = try game(["cafe"])
        let profile = try XCTUnwrap(e.supplierProfile(sellerID: MarketFiller.owner.computerID))
        XCTAssertEqual(profile.source, .government)
        XCTAssertEqual(profile.backdropID, "")
        XCTAssertEqual(profile.logoID, "")
        XCTAssertTrue(profile.funFacts.isEmpty)
    }

    func testTheTrackRecordFollowsRealDeliveries() throws {
        var (e, ids) = try game(["acctfirm", "cafe", "barber"])
        for _ in 0..<21 { e.nextDay() }
        try sign(&e, client: ids[1], seller: ids[0], good: "accounting")
        try sign(&e, client: ids[2], seller: ids[0], good: "accounting")
        for _ in 0..<35 { e.nextDay() }
        let profile = try XCTUnwrap(e.supplierProfile(sellerID: "co:\(ids[0])"))
        XCTAssertEqual(profile.track.clientCount, 2)
        XCTAssertGreaterThan(profile.track.unitsDelivered, 0)
        XCTAssertEqual(profile.track.deliveryReliability, 1)
        XCTAssertTrue(profile.milestones.contains { $0.title == "Signed its first business client" })
        XCTAssertGreaterThan(profile.track.missFreeWeeks, 0)
    }
}
