import XCTest
import GameCore
import Businesses
@testable import SaveSystem
@testable import Simulation

enum GoldenSaveGenerator {
    static let outputDirectoryVariable = "LEDGER_GOLDEN_OUT"
    static let fileName = "save_native_v26_cafe.ledgersave"
    static let weeksPlayed = 12
    static let pinnedServerTime: Double = 1_766_232_000
    static let savedAt = Date(timeIntervalSinceReferenceDate: 811_692_800)

    static func play() throws -> GameEngine {
        var e = try ScenarioTests.engine("UK", seed: 11)
        _ = ScenarioTests.start(&e, "cafe", name: "Highlwell Ltd")
        for _ in 0..<(weeksPlayed * 7) { e.orderWhatIsShort(); _ = e.nextDay() }
        return e
    }

    static func write(to directory: URL) throws -> URL {
        TrustedClock.sync(serverTime: pinnedServerTime)
        defer { TrustedClock.reset() }
        let e = try play()
        let store = try SaveStore(directory: directory)
        try store.save(e.state, summary: store.summary(of: e.state, trades: try TradeCatalog.bundled(), now: savedAt))
        let written = directory.appendingPathComponent("current.ledgersave")
        let tree = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: written))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let target = directory.appendingPathComponent(fileName)
        try encoder.encode(tree).write(to: target)
        return target
    }
}

final class GoldenSaveGeneratorTests: XCTestCase {
    func testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites() throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-golden-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let generated = try GoldenSaveGenerator.write(to: scratch)
        if let out = ProcessInfo.processInfo.environment[GoldenSaveGenerator.outputDirectoryVariable] {
            let target = URL(fileURLWithPath: out).appendingPathComponent(GoldenSaveGenerator.fileName)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: generated, to: target)
        }
        let fixture = try SaveVersionTests.fixture("save_native_v26_cafe")
        let fresh = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: generated))
        XCTAssertEqual(JSONValue.object(fixture), fresh, "regenerate with \(GoldenSaveGenerator.outputDirectoryVariable)=<Golden directory>")
    }
}
