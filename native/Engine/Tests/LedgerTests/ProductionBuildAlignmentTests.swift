import XCTest
@testable import Production

final class ProductionBuildAlignmentTests: XCTestCase {
    func testConstructionMaterialPricesMatchBuildModule() throws {
        let sourcesRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let override = ProcessInfo.processInfo.environment["LEDGER_BUILDINGS_JSON"]
        let buildings = override.map { URL(fileURLWithPath: $0) } ?? sourcesRoot.appendingPathComponent("Property/Resources/buildings.json")
        let production = sourcesRoot.appendingPathComponent("Production/Resources/production.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: buildings.path), "buildings.json not on this branch")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: buildings)) as? [String: Any])
        let expected = try XCTUnwrap(root["materialPrices"] as? [String: Double])
        let goods = try JSONDecoder().decode(ProductionCatalogue.self, from: Data(contentsOf: production)).goods
        XCTAssertEqual(Set(expected.keys), Set(goods.filter(\.construction).map(\.id.rawValue)))
        for (material, price) in expected {
            let good = goods.first { $0.id.rawValue == material }
            XCTAssertEqual(good?.basePrice, price, material)
            XCTAssertEqual(good?.unit, .buildUnit, material)
        }
    }
}
