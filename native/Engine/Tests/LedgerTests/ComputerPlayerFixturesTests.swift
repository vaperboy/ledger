import XCTest
import GameCore
import Property
@testable import PlayerMarket
@testable import ComputerPlayers

enum ComputerPlayerFixtures {
    static let bread = GoodID(rawValue: "bread")
    static let flour = GoodID(rawValue: "flour")
    static let milk = GoodID(rawValue: "milk")
    static let country = "NO"
    static let today = 100

    static func profile(roles: [ComputerPlayerRole] = ComputerPlayerRole.allCases, boldness: Double = 0.5, id: String = "cp-NO-1") -> ComputerPlayerProfile {
        ComputerPlayerProfile(id: id, homeCountryCode: country, roles: roles, temperament: Temperament(boldness: boldness))
    }

    static func goods() -> [GoodMarketInfo] {
        [
            GoodMarketInfo(good: bread, referencePrice: 10, isEssential: true, weeklyDemand: 5),
            GoodMarketInfo(good: flour, referencePrice: 4, isEssential: true, weeklyDemand: 10),
            GoodMarketInfo(good: milk, referencePrice: 3, isEssential: false, weeklyDemand: 4),
        ]
    }

    static func market(listings: [Listing] = [], today: Int = today) -> CountryMarketView {
        CountryMarketView(countryCode: country, today: today, listings: listings, goods: goods(), kindReferencePrices: [.equipmentOrVehicle: 5000, .buildingForRent: 1500])
    }

    static func listing(id: Int, seller: String, good: GoodID, quantity: Int = 50, price: Double, listedOn: Int = today - 1, expires: Int = today + 27) -> Listing {
        Listing(id: id, seller: .player(seller), kind: .goods, countryCode: country, good: good, assets: [], quantity: quantity, unitPrice: price, listedOnDay: listedOn, expiresOnDay: expires, leaseTermMonths: nil, bundle: nil)
    }

    static func rentListing(id: Int, seller: String, asset: AssetRef, rent: Double, listedOn: Int = today - 1, expires: Int = today + 27) -> Listing {
        Listing(id: id, seller: .player(seller), kind: .buildingForRent, countryCode: country, good: nil, assets: [asset], quantity: 1, unitPrice: rent, listedOnDay: listedOn, expiresOnDay: expires, leaseTermMonths: 12, bundle: nil)
    }

    static func equipmentListing(id: Int, seller: String, asset: AssetRef, price: Double, listedOn: Int = today - 1, expires: Int = today + 27) -> Listing {
        Listing(id: id, seller: .player(seller), kind: .equipmentOrVehicle, countryCode: country, good: nil, assets: [asset], quantity: 1, unitPrice: price, listedOnDay: listedOn, expiresOnDay: expires, leaseTermMonths: nil, bundle: nil)
    }

    static func lease(id: Int, landlord: String, building: AssetRef, missed: Int) -> Lease {
        Lease(id: id, building: building, landlord: .player(landlord), tenant: .player("someone"), monthlyRent: 1500, termMonths: 12, startDay: 0, nextRentDueDay: 120, missedPayments: missed)
    }

    static func plan(_ profile: ComputerPlayerProfile, _ holdings: ComputerPlayerHoldings, _ market: CountryMarketView, recipes: [ProducerRecipe] = [], seed: Int = 7) -> [PlannedAction] {
        ComputerPlayerPlanner.plan(profile: profile, holdings: holdings, market: market, recipes: recipes, seed: seed)
    }
}

final class ComputerPlayerFixturesTests: XCTestCase {
    func testEmptyHoldingsWithoutCashPlanNothing() {
        let actions = ComputerPlayerFixtures.plan(ComputerPlayerFixtures.profile(), ComputerPlayerHoldings(cash: 0), ComputerPlayerFixtures.market())
        XCTAssertTrue(actions.isEmpty)
    }

    func testMissingEssentialGoodsListsGoodsWithoutLiveOffer() {
        let offer = ComputerPlayerFixtures.listing(id: 1, seller: "other", good: ComputerPlayerFixtures.bread, price: 10)
        let view = ComputerPlayerFixtures.market(listings: [offer])
        XCTAssertEqual(view.missingEssentialGoods, [ComputerPlayerFixtures.flour])
    }
}
