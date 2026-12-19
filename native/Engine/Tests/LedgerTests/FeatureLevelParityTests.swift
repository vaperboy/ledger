import XCTest
import Businesses

final class FeatureLevelParityTests: XCTestCase {
    private func serverLevels() throws -> [String: Int] {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directory = repository.appendingPathComponent("supabase/migrations")
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        var levels: [String: Int] = [:]
        for file in files where file.hasSuffix(".sql") {
            let text = try String(contentsOf: directory.appendingPathComponent(file), encoding: .utf8)
            for removed in text.components(separatedBy: "-- feature_levels:removed:begin\n").dropFirst() {
                guard let block = removed.components(separatedBy: "-- feature_levels:removed:end").first else { continue }
                for line in block.split(separator: "\n") {
                    let name = line.filter { $0.isLetter || $0 == "_" }
                    levels[String(name)] = nil
                }
            }
            let sections = text.components(separatedBy: "-- feature_levels:begin\n")
            guard sections.count > 1, let block = sections.last?.components(separatedBy: "-- feature_levels:end").first else { continue }
            for line in block.split(separator: "\n") {
                let parts = line.split(whereSeparator: { "(),' ".contains($0) })
                if parts.count == 2, let level = Int(parts[1]) { levels[String(parts[0])] = level }
            }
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
        XCTAssertTrue(known.subtracting(server.keys).isSubset(of: opensAtStart))
    }
}
