import XCTest
import GameCore
@testable import Property

final class AreaLifeTests: XCTestCase {
    private let tuning = AreaTuning.bundled

    private func near(_ category: String, _ distance: Int = 500, key: Int = 1, trade: String? = nil, m2: Int = 1500, filtered: Bool = false, solar: Bool = false) -> AreaNeighbour {
        AreaNeighbour(key: key, category: category, trade: trade, distance: distance, m2: m2, filtered: filtered, solar: solar)
    }

    private func shop(_ trade: String, _ owner: String = "a", days: Int = 60, customers: Int = 100) -> AreaShop {
        AreaShop(trade: trade, owner: owner, openDays: days, weeklyCustomers: customers)
    }

    func testEventNightsFillNearbyStreetsInTheEveningOnly() {
        let stadium = near("leisure", m2: 3000)
        let night = (0..<200).first { AreaCrowds.eventTonight(stadium, day: $0, seed: 7) }!
        let quiet = (0..<200).first { !AreaCrowds.eventTonight(stadium, day: $0, seed: 7) }!
        let busy = AreaCrowds.footfallPercent([stadium], day: night, hour: 20, seed: 7)
        XCTAssertGreaterThan(busy, 130)
        XCTAssertEqual(AreaCrowds.footfallPercent([stadium], day: night, hour: 9, seed: 7), 100)
        XCTAssertEqual(AreaCrowds.footfallPercent([stadium], day: quiet, hour: 20, seed: 7), 100)
        XCTAssertEqual(AreaCrowds.footfallPercent([near("leisure", 9000)], day: night, hour: 20, seed: 7), 100)
        XCTAssertLessThanOrEqual(AreaCrowds.footfallPercent(Array(repeating: stadium, count: 20), day: night, hour: 20, seed: 7), tuning.crowd.maxPercent)
        XCTAssertGreaterThan(AreaCrowds.earningsPercent("parking", footfallPercent: busy), AreaCrowds.earningsPercent("food", footfallPercent: busy))
        XCTAssertEqual(AreaCrowds.earningsPercent("office", footfallPercent: busy), 100)
    }

    func testNightclubAndFactoryLowerHomesAndFiltersSolarAndParksHelp() {
        let club = AreaEnvironment.homeValuePercent(AreaEnvironment.air([near("nightclub")]))
        XCTAssertLessThan(club, 100)
        XCTAssertGreaterThan(club, 85)
        let dirty = AreaEnvironment.air([near("factory")])
        XCTAssertGreaterThan(dirty.smoke, 0)
        let filtered = AreaEnvironment.air([near("factory", filtered: true, solar: true)])
        XCTAssertLessThan(filtered.smoke, dirty.smoke)
        XCTAssertLessThan(filtered.noise, dirty.noise)
        let parked = AreaEnvironment.air([near("factory"), near("park", key: 2)])
        XCTAssertGreaterThan(AreaEnvironment.homeValuePercent(parked), AreaEnvironment.homeValuePercent(dirty))
        XCTAssertEqual(AreaEnvironment.valuePercent("office", air: dirty), 100)
        let power = AreaEnvironment.weeklyPower("factory", m2: 1000, solar: false)[GoodID(rawValue: "power")]!
        XCTAssertLessThan(AreaEnvironment.weeklyPower("factory", m2: 1000, solar: true)[GoodID(rawValue: "power")]!, power)
        XCTAssertTrue(AreaEnvironment.weeklyPower("shop", m2: 100, solar: false).isEmpty)
    }

    func testLandGivesRawGoodsFromGeographyAndSurveyFindsMore() {
        let inland = AreaSite(key: 3, area: 5)
        let coast = AreaSite(key: 3, area: 5, waterDistance: 100, forestDistance: 100, hillDistance: 100)
        XCTAssertFalse(AreaResources.deposits(inland, surveyed: true, seed: 1).contains { [.fishing, .forest, .stone].contains($0.resource) })
        XCTAssertTrue(AreaResources.deposits(AreaSite(key: 3, area: 0, waterDistance: 0), surveyed: true, seed: 1).isEmpty)
        var found = 0
        for key in 0..<400 {
            var site = coast
            site.key = key
            let before = AreaResources.deposits(site, surveyed: false, seed: 1)
            let after = AreaResources.deposits(site, surveyed: true, seed: 1)
            XCTAssertFalse(before.contains { $0.resource == .oil })
            XCTAssertEqual(after.filter { !$0.found }, before)
            found += after.filter(\.found).count
        }
        XCTAssertGreaterThan(found, 0)
        let logs = GoodID(rawValue: "logs")
        XCTAssertEqual(AreaResources.yieldPercent(logs, deposits: []), tuning.resources.yieldWithout)
        XCTAssertEqual(AreaResources.yieldPercent(logs, deposits: [AreaDeposit(resource: .forest, richness: 100, found: false)]), 120)
        XCTAssertEqual(AreaResources.yieldPercent(GoodID(rawValue: "bread"), deposits: []), 100)
        XCTAssertEqual(AreaResources.resource(for: GoodID(rawValue: "salmon")), .fishing)
        XCTAssertEqual(AreaResources.resource(for: GoodID(rawValue: "fuel")), .oil)
        XCTAssertEqual(AreaResources.surveyCost(landM2: 10), tuning.resources.surveyMinimumCost)
    }

    func testRiverAndBreakInsRaisePremiumsAndOwnersCanLowerThem() {
        let river = AreaSite(key: 1, blockKey: 1, area: 3, waterDistance: 0)
        let hill = AreaSite(key: 1, blockKey: 1, area: 3)
        let wet = AreaRisk.reading(river, neighbours: [], seed: 4)
        let dry = AreaRisk.reading(hill, neighbours: [], seed: 4)
        XCTAssertEqual(wet.flood, 100)
        XCTAssertEqual(dry.flood, 0)
        XCTAssertGreaterThan(AreaRisk.premiumPercent(wet), AreaRisk.premiumPercent(dry))
        let safe = AreaRisk.reading(river, neighbours: [], measures: Set(AreaMeasure.allCases), seed: 4)
        XCTAssertLessThan(safe.flood, wet.flood)
        XCTAssertLessThan(safe.breakIn, wet.breakIn)
        XCTAssertLessThan(AreaRisk.premiumPercent(safe), AreaRisk.premiumPercent(wet))
        XCTAssertGreaterThan(AreaRisk.stormSeverity(1, reading: wet), AreaRisk.stormSeverity(1, reading: safe))
        XCTAssertLessThan(AreaRisk.loanValuePercent(wet), AreaRisk.loanValuePercent(safe))
        XCTAssertEqual(AreaRisk.loanValue(BuildingValue(building: 600, land: 400), percent: 80), 800)
        XCTAssertGreaterThan(AreaRisk.measureCost(.floodBarrier, buildingValue: 1_000_000), 0)
    }

    func testStreetRisesOnlyWithRealVarietyAndNotEveryStreetTakesOff() {
        func input(_ key: Int, price: Int = 70, cafes: [String] = ["a", "b", "c"], parks: Int = 2, homes: Int = 5) -> AreaRiseInput {
            AreaRiseInput(streetKey: key, pricePercentOfCity: price, cafeOwners: cafes, parks: parks, renovatedHomes: homes)
        }
        let lucky = (0..<100).first { AreaRise.takesOff(streetKey: $0, seed: 9) }!
        let stuck = (0..<100).first { !AreaRise.takesOff(streetKey: $0, seed: 9) }!
        XCTAssertEqual(AreaRise.weekly(level: 0, input: input(lucky), seed: 9), tuning.rise.riseWeekly)
        var up = 0, held = 0
        for _ in 0..<60 {
            up = AreaRise.weekly(level: up, input: input(lucky), seed: 9)
            held = AreaRise.weekly(level: held, input: input(stuck), seed: 9)
        }
        XCTAssertTrue(AreaRise.isUpAndComing(level: up))
        XCTAssertEqual(held, tuning.rise.stuckCeiling)
        XCTAssertEqual(AreaRise.target(input(lucky, price: 130), level: 0, seed: 9), 0)
        XCTAssertEqual(AreaRise.target(input(lucky, cafes: Array(repeating: "a", count: 9), parks: 0, homes: 0), level: 0, seed: 9), 0)
        XCTAssertEqual(AreaRise.weekly(level: 50, input: input(lucky, cafes: [], parks: 0, homes: 0), seed: 9), 48)
        XCTAssertGreaterThan(AreaRise.footfallPercent(level: up), 100)
    }

    func testFittingShopsLiftEachOtherAndNameTheStreet() {
        let street = [shop("cafe"), shop("restaurant", "b"), shop("bakery", "c"), shop("cafe", "d")]
        XCTAssertEqual(AreaStreets.liftPercent(street[0], street: street), 108)
        XCTAssertEqual(AreaStreets.theme(street)?.name, "Food Street")
        let fake = [shop("cafe"), shop("restaurant", days: 1), shop("bakery", customers: 0), shop("cafe")]
        XCTAssertNil(AreaStreets.theme(fake))
        XCTAssertEqual(AreaStreets.liftPercent(fake[0], street: fake), 100)
        XCTAssertNil(AreaStreets.theme(Array(repeating: shop("cafe"), count: 8)))
    }

    func testStreetOfTheMonthCountsOneVotePerPlayer() {
        var votes: [AreaVote] = []
        for voter in ["a", "b", "c"] { votes = AreaStreets.cast(AreaVote(voter: voter, street: "High", month: 2), into: votes) }
        for _ in 0..<5 { votes = AreaStreets.cast(AreaVote(voter: "d", street: "Low", month: 2), into: votes) }
        XCTAssertEqual(votes.count, 4)
        XCTAssertEqual(AreaStreets.winner(votes, month: 2, streets: ["High", "Low"]), AreaPlaque(street: "High", month: 2, votes: 3))
        XCTAssertNil(AreaStreets.winner(votes, month: 3, streets: ["High", "Low"]))
        XCTAssertNil(AreaStreets.winner(votes, month: 2, streets: ["Low"]))
    }

    func testMapLayersAnswerForTheAskingPlayer() {
        var place = AreaMapPlace(footfall: 200, typicalFootfall: 100, price: 500, pricePerM2: 50, typicalPricePerM2: 100, noise: 60, holder: nil, suits: true)
        let asker = AreaAsker(player: "me", money: 1000)
        func rate(_ layer: AreaLayer, _ who: AreaAsker? = nil) -> AreaRating { AreaMapLayers.rating(layer, place: place, asker: who ?? asker) }
        XCTAssertEqual(AreaLayer.allCases.map { rate($0) }, [.good, .good, .bad, .good])
        XCTAssertEqual(rate(.prices, AreaAsker(player: "me", money: 1)), .bad)
        XCTAssertEqual(rate(.free, AreaAsker(player: "me", money: 1)), .neutral)
        XCTAssertEqual(rate(.noise, AreaAsker(player: "me", money: 1, noisyTrade: true)), .good)
        place.holder = "other"
        XCTAssertEqual(rate(.free), .bad)
        place.holder = "me"
        XCTAssertEqual(rate(.free), .neutral)
    }

    func testWhyGivesThreePlainReasonsFromTheBiggestFactors() {
        let neighbours = (0..<8).map { near("office", 2000, key: $0) } + [near("food", 900, key: 20, trade: "cafe"), near("food", 900, key: 21, trade: "cafe")]
        let lines = AreaWhy.lines(AreaWhyInput(neighbours: neighbours, trade: "cafe"))
        XCTAssertEqual(lines, ["Many offices nearby", "Two cafés close by", "No parking"])
        XCTAssertEqual(AreaWhy.lines(AreaWhyInput(neighbours: neighbours, trade: "cafe")), lines)
        XCTAssertEqual(AreaWhy.lines(AreaWhyInput(neighbours: [])), ["No parking", "Quiet and clean", "Steady passing trade"])
    }

    func testTuningNamesOnlyKnownThings() {
        XCTAssertEqual(Set(tuning.resources.goods.keys), Set(AreaResource.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(tuning.risk.measures.keys), Set(AreaMeasure.allCases.map(\.rawValue)))
        XCTAssertEqual(tuning.risk.breakInByArea.count, 6)
    }
}
