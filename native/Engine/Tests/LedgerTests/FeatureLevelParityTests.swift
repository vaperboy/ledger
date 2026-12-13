import XCTest
import Businesses

final class FeatureLevelParityTests: XCTestCase {
    private func serverLevels() throws -> [String: Int] {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let migration = repository.appendingPathComponent("supabase/migrations/0116_feature_levels.sql")
        let text = try String(contentsOf: migration, encoding: .utf8)
        let block = try XCTUnwrap(text.components(separatedBy: "-- feature_levels:begin\n").last?.components(separatedBy: "-- feature_levels:end").first)
        var levels: [String: Int] = [:]
        for line in block.split(separator: "\n") {
            let parts = line.split(whereSeparator: { "(),' ".contains($0) })
            if parts.count == 2, let level = Int(parts[1]) { levels[String(parts[0])] = level }
        }
        return levels
    }

    func testTheServerGatesAreTheEngineUnlockTable() throws {
        let server = try serverLevels()
        let engine = Dictionary(uniqueKeysWithValues: FeatureUnlocks.table.map { ($0.feature.rawValue, $0.level) })
        XCTAssertEqual(server, engine)
        XCTAssertEqual(engine.count, FeatureUnlocks.table.count)
        XCTAssertEqual(engine.values.min(), 2)
        XCTAssertEqual(engine.values.max(), 22)
    }

    func testEveryGatedFeatureIsKnownToTheEngineAndTheServerTableHasNoExtras() throws {
        let server = try serverLevels()
        let known = Set(LevelFeature.allCases.map(\.rawValue))
        XCTAssertTrue(Set(server.keys).isSubset(of: known))
        let opensAtStart = Set(FeatureUnlocks.startingFeatures.map(\.rawValue))
        XCTAssertEqual(known.subtracting(server.keys), opensAtStart)
    }
}
