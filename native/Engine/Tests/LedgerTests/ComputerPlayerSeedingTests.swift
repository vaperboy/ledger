import XCTest
import Countries
@testable import ComputerPlayers

final class ComputerPlayerSeedingTests: XCTestCase {
    func testTwoProfilesPerCountry() throws {
        let book = try CountryBook.bundled()
        let profiles = ComputerPlayerSeeder.profiles(book: book, seed: 1)
        XCTAssertEqual(profiles.count, book.countries.count * 2)
        XCTAssertEqual(profiles.count, 46)
        for country in book.countries {
            XCTAssertEqual(profiles.filter { $0.homeCountryCode == country.code }.count, 2)
        }
    }

    func testEveryCountryCoversStockEquipmentAndBuildings() throws {
        let book = try CountryBook.bundled()
        let profiles = ComputerPlayerSeeder.profiles(book: book, seed: 1)
        for country in book.countries {
            let local = profiles.filter { $0.homeCountryCode == country.code }
            for role in [ComputerPlayerRole.goodsSeller, .equipmentDealer, .landlord, .businessOperator] {
                XCTAssertEqual(local.filter { $0.has(role) }.count, 2, "\(country.code) \(role)")
            }
            XCTAssertTrue(local.contains { $0.has(.producer) })
        }
    }

    func testIdsAreUniqueAndOwnersDiffer() {
        let profiles = ComputerPlayerSeeder.profiles(countryCodes: ["NO", "SE", "DE"], seed: 5)
        XCTAssertEqual(Set(profiles.map(\.id)).count, 6)
        XCTAssertEqual(Set(profiles.map(\.owner)).count, 6)
    }

    func testSeedingIsDeterministicAndSeedDependent() {
        let a = ComputerPlayerSeeder.profiles(countryCodes: ["NO", "SE"], seed: 5)
        let b = ComputerPlayerSeeder.profiles(countryCodes: ["NO", "SE"], seed: 5)
        let c = ComputerPlayerSeeder.profiles(countryCodes: ["NO", "SE"], seed: 6)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a.map(\.temperament), c.map(\.temperament))
    }

    func testFirstSlotIsMoreCautiousThanSecond() {
        for seed in 0..<20 {
            let pair = ComputerPlayerSeeder.profiles(countryCodes: ["NO"], seed: seed)
            XCTAssertLessThan(pair[0].temperament.boldness, pair[1].temperament.boldness)
        }
    }

    func testTemperamentIsClampedAndNudgesStayInsideBand() {
        XCTAssertEqual(Temperament(boldness: 7).boldness, 1)
        XCTAssertEqual(Temperament(boldness: -3).boldness, 0)
        for boldness in stride(from: 0.0, through: 1.0, by: 0.25) {
            let temperament = Temperament(boldness: boldness)
            XCTAssertLessThan(abs(temperament.priceNudge), 0.05)
            XCTAssertLessThan(temperament.restockCeiling, 1)
        }
    }
}
