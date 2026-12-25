import XCTest
import GameCore
import Countries
@testable import Property

final class CityLocalRulesTests: XCTestCase {
    private let towns = [("NO", "oslo"), ("UK", "lon"), ("JP", "tyo")]

    private func places(_ country: String, _ city: String) throws -> [CityPlace] {
        let book = try CountryBook.bundled()
        let found = try XCTUnwrap(book[country]?.city(city))
        return CityLayout.places(CityProfile(countryCode: country, city: found))
    }

    private func digest(_ text: String) -> Int { CityHash.text(text) }

    func testNoiseIsMeasuredByDistanceAndSaysHowFar() throws {
        let all = try places("NO", "oslo")
        let homes = all.filter { $0.kind == .house }
        func nearest(_ place: CityPlace) -> Int {
            homes.filter { $0.id != place.id }.map { max(abs($0.x - place.x), abs($0.y - place.y)) }.min() ?? 1000
        }
        var seen = 0
        for place in all.prefix(1500) {
            let distance = nearest(place)
            let works = CityZones.noise("factory", at: place, country: "NO", city: "oslo")
            let bar = CityZones.noise("nightclub", at: place, country: "NO", city: "oslo")
            if distance <= 2 && !CityZones.isNightlife(place, country: "NO", city: "oslo") { XCTAssertEqual(bar, "Nightclubs: needs distance to homes, and a home is next door.", place.id) }
            if distance <= 6 && place.area != .harbour {
                XCTAssertEqual(works, "Factories: needs distance to homes, and a home is closer than 6 plots.", place.id)
                seen += 1
            }
        }
        XCTAssertGreaterThan(seen, 0)
        XCTAssertTrue(all.contains { CityZones.noise("factory", at: $0, country: "NO", city: "oslo") == nil })
    }

    func testEveryCityHasOneLocalRuleAndItsListsSaySo() throws {
        let book = try CountryBook.bundled()
        var seen: Set<CityLocalRule> = []
        for country in book.countries {
            for city in country.cities {
                let rule = CityZones.localRule(country: country.code, city: city.id)
                seen.insert(rule)
                if rule == .woodenOldTown {
                    let place = try XCTUnwrap(try places(country.code, city.id).first { $0.area == .oldTown })
                    let read = CityZones.placeRules(trade: nil, at: place, country: country.code, city: city.id)
                    XCTAssertEqual(read.styleReason, "Old town: wooden houses only.")
                    XCTAssertFalse(read.styles.isEmpty)
                    XCTAssertTrue(read.styles.allSatisfy { CityTuning.bundled.localRules.woodenStyles.contains($0) })
                    return XCTAssertTrue(read.colours.isEmpty)
                }
            }
        }
        XCTFail("no wooden town among \(seen)")
    }

    func testQuietAfterElevenClosesBarsNextToHomes() throws {
        let book = try CountryBook.bundled()
        let found = try XCTUnwrap(book.countries.lazy.flatMap { c in c.cities.map { (c.code, $0.id) } }.first { CityZones.localRule(country: $0.0, city: $0.1) == .quietAfter23 })
        let all = try places(found.0, found.1)
        let beside = try XCTUnwrap(all.first { CityZones.closingHour("food", at: $0, country: found.0, city: found.1) != nil })
        XCTAssertEqual(CityZones.closingHour("food", at: beside, country: found.0, city: found.1), 23)
        XCTAssertNil(CityZones.closingHour("office", at: beside, country: found.0, city: found.1))
        XCTAssertEqual(CityZones.placeRules(trade: "restaurant", at: beside, country: found.0, city: found.1).quietReason, "Quiet after 23: homes are close, so it closes at 23.")
    }

    func testServerAndAppAgreeOnNoiseAndLocalRules() throws {
        let book = try CountryBook.bundled()
        let rules = book.countries.flatMap { c in c.cities.map { "\(c.code).\($0.id)=\(CityZones.localRule(country: c.code, city: $0.id).rawValue)" } }.sorted()
        let sql = try String(contentsOf: URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../../supabase/tests/city_noise.sql").standardized, encoding: .utf8)
        let ruleDigest = digest(rules.joined(separator: ","))
        XCTAssertTrue(sql.contains("\(ruleDigest)"), "rules \(ruleDigest)")
        for (country, city) in towns {
            let loud = try places(country, city).filter { $0.block < 12 }.sorted { $0.id < $1.id }.map { place in
                "\(place.id)=\(CityZones.noise("factory", at: place, country: country, city: city) == nil ? 0 : 1)\(CityZones.noise("nightclub", at: place, country: country, city: city) == nil ? 0 : 1)"
            }
            let found = digest(loud.joined(separator: ","))
            XCTAssertTrue(sql.contains("'\(city)', \(found)"), "\(city) \(found)")
        }
    }
}

final class CityNightlifeTests: XCTestCase {
    func testOneStretchInTheCentreAllowsBoldStylesAndClubs() throws {
        let book = try CountryBook.bundled()
        let found = try XCTUnwrap(book["NO"]?.city("oslo"))
        let all = CityLayout.places(CityProfile(countryCode: "NO", city: found))
        let night = all.filter { CityZones.isNightlife($0, country: "NO", city: "oslo") }
        let blocks = Set(night.map(\.block)).sorted()
        XCTAssertEqual(blocks.count, 5)
        XCTAssertEqual(blocks, Array(blocks[0]...(blocks[0] + 4)))
        XCTAssertTrue(night.allSatisfy { $0.area == .centre })
        let inside = try XCTUnwrap(night.first)
        let outside = try XCTUnwrap(all.first { $0.area == .centre && !CityZones.isNightlife($0, country: "NO", city: "oslo") })
        XCTAssertNil(CityZones.styleRefusal("neon", at: inside, country: "NO", city: "oslo"))
        XCTAssertEqual(CityZones.styleRefusal("neon", at: outside, country: "NO", city: "oslo"), "Bold styles are only allowed on the nightlife street.")
        XCTAssertTrue(night.allSatisfy { CityZones.noise("nightclub", at: $0, country: "NO", city: "oslo") == nil })
        XCTAssertEqual(CityZones.placeRules(trade: "nightclub", at: inside, country: "NO", city: "oslo").boldStyles, ["neon"])
        XCTAssertFalse(CityZones.placeRules(trade: nil, at: outside, country: "NO", city: "oslo").nightlife)
        let sql = try String(contentsOf: URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../../supabase/tests/city_noise.sql").standardized, encoding: .utf8)
        let digest = CityHash.text(night.map(\.id).sorted().joined(separator: ","))
        XCTAssertTrue(sql.contains("\(digest)"), "nightlife \(digest)")
    }
}

final class CityVarietyTests: XCTestCase {
    func testPlacesOfEveryAreaVaryInSizeAndRent() throws {
        let book = try CountryBook.bundled()
        for (country, city) in [("UK", "lon"), ("NO", "oslo"), ("JP", "tyo")] {
            let found = try XCTUnwrap(book[country]?.city(city))
            let all = CityLayout.places(CityProfile(countryCode: country, city: found))
            for area in CityArea.allCases {
                let ready = all.filter { $0.area == area && $0.role == .ready }
                XCTAssertGreaterThan(ready.count, 20, "\(city) \(area)")
                let wanted = min(40, ready.count / 3)
                XCTAssertGreaterThanOrEqual(Set(ready.map(\.floorM2)).count, wanted, "\(city) \(area) sizes")
                XCTAssertGreaterThanOrEqual(Set(ready.map(\.baseRent)).count, wanted, "\(city) \(area) rents")
                let same = Dictionary(grouping: ready) { "\($0.kind.rawValue) \($0.floorM2) \($0.baseRent)" }.values.map(\.count).max() ?? 0
                XCTAssertLessThanOrEqual(same * 12, ready.count, "\(city) \(area) \(same) alike of \(ready.count)")
            }
        }
    }
}
