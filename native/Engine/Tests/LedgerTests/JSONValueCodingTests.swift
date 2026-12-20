import XCTest
import GameCore
@testable import Simulation

final class JSONValueCodingTests: XCTestCase {
    private struct Edge: Codable, Equatable {
        var int: Int
        var small: Int8
        var unsigned: UInt32
        var double: Double
        var float: Float
        var text: String
        var flag: Bool
        var maybe: Int?
        var maybeText: String?
        var list: [Double]
        var nested: [String: [Int]]
        var intKeyed: [Int: String]
        var date: Date
        var blob: Data
        var link: URL
        var tree: JSONValue
        var tuple: [[Int]]
        var kind: Kind
    }

    private enum Kind: String, Codable { case first, second }

    private func legacyEncode<T: Encodable>(_ value: T) -> JSONValue {
        guard let data = try? JSONEncoder().encode(value), let decoded = try? JSONDecoder().decode(JSONValue.self, from: data) else { return .null }
        return decoded
    }

    private func legacyDecode<T: Decodable>(_ value: JSONValue, as type: T.Type) -> T? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func edge() -> Edge {
        Edge(int: -7, small: 12, unsigned: 4_000_000_000, double: 0.1 + 0.2, float: 0.1, text: "quote \" slash / unicode é \u{1F600}", flag: true,
             maybe: nil, maybeText: "x", list: [1, 2.5, -0.0, 1e300, 1e-300, 9_007_199_254_740_993], nested: ["a": [1, 2], "b": []],
             intKeyed: [3: "c", 1: "a"], date: Date(timeIntervalSinceReferenceDate: 811_692_800.5), blob: Data([1, 2, 3, 255]),
             link: URL(string: "https://example.com/a?b=c")!,
             tree: .object(["n": .number(3), "f": .number(2.5), "big": .number(1e20), "s": "t", "a": .array([.number(1), .string("x"), JSONValue.null, .bool(true)]), "nan": .number(.nan)]),
             tuple: [[1], [], [2, 3]], kind: .second)
    }

    func testEncodingMatchesTheJSONTextRoundTrip() {
        let e = edge()
        XCTAssertEqual(JSONValue(encoding: e), legacyEncode(e))
        XCTAssertEqual(JSONValue(encoding: [e, e]), legacyEncode([e, e]))
        XCTAssertEqual(JSONValue(encoding: 5), legacyEncode(5))
        XCTAssertEqual(JSONValue(encoding: "s"), legacyEncode("s"))
        XCTAssertEqual(JSONValue(encoding: [Int: Double]()), legacyEncode([Int: Double]()))
        XCTAssertEqual(JSONValue(encoding: Optional<Int>.none), legacyEncode(Optional<Int>.none))
    }

    func testANegativeZeroReadsBackAsZeroLikeTheTextRoundTrip() {
        struct Pair: Codable, Equatable { var value: Double; var tree: JSONValue }
        let stored = JSONValue.object(["value": .number(-0.0), "tree": .array([.number(-0.0), .number(2)])])
        let fast = stored.decoded(as: Pair.self)
        let slow = legacyDecode(stored, as: Pair.self)
        XCTAssertEqual(fast, slow)
        XCTAssertEqual(fast?.value.sign, .plus)
        XCTAssertEqual(slow?.value.sign, .plus)
        guard case .number(let inTree)? = fast?.tree.array.first else { return XCTFail("tree") }
        XCTAssertEqual(inTree.sign, .plus)
        XCTAssertEqual(Double(-0.0).description, "-0.0")
        guard case .number(let encoded) = JSONValue(encoding: -0.0), case .number(let legacy) = legacyEncode(-0.0) else { return XCTFail("encoding") }
        XCTAssertEqual(encoded.sign, legacy.sign)
    }

    func testANonFiniteNumberMakesTheWholeEncodingNull() {
        struct Bad: Codable { var a: Int; var b: Double }
        XCTAssertEqual(JSONValue(encoding: Bad(a: 1, b: .infinity)), .null)
        XCTAssertEqual(JSONValue(encoding: Bad(a: 1, b: .infinity)), legacyEncode(Bad(a: 1, b: .infinity)))
        XCTAssertEqual(JSONValue(encoding: [1.0, .nan]), legacyEncode([1.0, .nan]))
    }

    func testDecodingMatchesTheJSONTextRoundTrip() {
        let tree = legacyEncode(edge())
        let fast: Edge? = tree.decoded(as: Edge.self)
        let slow: Edge? = legacyDecode(tree, as: Edge.self)
        XCTAssertNotNil(fast)
        XCTAssertEqual(fast?.int, slow?.int)
        XCTAssertEqual(fast?.intKeyed, slow?.intKeyed)
        XCTAssertEqual(fast?.date, slow?.date)
        XCTAssertEqual(fast?.blob, slow?.blob)
        XCTAssertEqual(fast?.link, slow?.link)
        XCTAssertEqual(fast?.float, slow?.float)
        XCTAssertEqual(fast?.list, slow?.list)
        XCTAssertEqual(JSONValue(encoding: fast), JSONValue(encoding: slow))
    }

    func testDecodingRefusesTheSameMismatchesAsJSONDecoder() {
        let cases: [(JSONValue, String)] = [
            (.number(2.5), "Int"), (.number(300), "Int8"), (.number(-1), "UInt"), (.string("1"), "Int"), (.bool(true), "Int"), (.number(1), "Bool"),
            (.null, "Int"), (.number(.nan), "Double"), (.string("x"), "Double"), (.number(1), "String"), (.array([.number(1)]), "Obj"), (.object([:]), "Arr")
        ]
        for (value, kind) in cases {
            switch kind {
            case "Int": XCTAssertEqual(value.decoded(as: Int.self), legacyDecode(value, as: Int.self), "\(value)")
            case "Int8": XCTAssertEqual(value.decoded(as: Int8.self), legacyDecode(value, as: Int8.self), "\(value)")
            case "UInt": XCTAssertEqual(value.decoded(as: UInt.self), legacyDecode(value, as: UInt.self), "\(value)")
            case "Bool": XCTAssertEqual(value.decoded(as: Bool.self), legacyDecode(value, as: Bool.self), "\(value)")
            case "Double": XCTAssertEqual(value.decoded(as: Double.self), legacyDecode(value, as: Double.self), "\(value)")
            case "String": XCTAssertEqual(value.decoded(as: String.self), legacyDecode(value, as: String.self), "\(value)")
            case "Obj": XCTAssertEqual(value.decoded(as: Edge.self) == nil, legacyDecode(value, as: Edge.self) == nil)
            default: XCTAssertEqual(value.decoded(as: [Int].self), legacyDecode(value, as: [Int].self))
            }
        }
        XCTAssertEqual(JSONValue.object(["a": .number(1)]).decoded(as: [String: Int].self), ["a": 1])
    }

    func testMissingAndNullKeysDecodeLikeJSONDecoder() {
        struct Optionals: Codable, Equatable { var a: Int?; var b: String?; var c: [Int]? }
        for tree: JSONValue in [.object([:]), .object(["a": .null, "b": .null, "c": .null]), .object(["a": .number(3), "c": .array([.number(1)])]), .object(["a": .string("no")])] {
            XCTAssertEqual(tree.decoded(as: Optionals.self), legacyDecode(tree, as: Optionals.self))
        }
    }

    func testAPlayedGamesStoredWorldsRoundTripUnchanged() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        _ = ScenarioTests.start(&e, "cafe", name: "Highlwell Ltd")
        for _ in 0..<(14 * 7) { _ = e.nextDay() }
        var checked = 0
        for (key, value) in e.state.rest where !value.isNull {
            if let world = value.decoded(as: MarketWorld.self) {
                XCTAssertEqual(JSONValue(encoding: world), legacyEncode(world), key)
                XCTAssertEqual(world, legacyDecode(value, as: MarketWorld.self), key)
                checked += 1
            }
            if let reports = value.decoded(as: [String: [PeriodReport]].self) {
                XCTAssertEqual(JSONValue(encoding: reports), legacyEncode(reports), key)
                XCTAssertEqual(reports, legacyDecode(value, as: [String: [PeriodReport]].self), key)
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testReusingTheOldJSONOfTheMarketWorldGivesTheFullEncoding() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        _ = ScenarioTests.start(&e, "cafe", name: "Highlwell Ltd")
        for _ in 0..<(10 * 7) { _ = e.nextDay() }
        let old = e.state.marketWorld
        XCTAssertGreaterThan(old.market.listings.count, 3)
        XCTAssertEqual(Mirror(reflecting: old).children.count, 10, "a new MarketWorld field needs a line in incrementalJSON")
        let oldJSON = JSONValue(encoding: old)
        var changes: [MarketWorld] = [old]
        var priced = old
        priced.market.listings[1].unitPrice += 1
        changes.append(priced)
        var shorter = old
        shorter.market.listings.remove(at: 2)
        shorter.market.nextListingID += 1
        changes.append(shorter)
        var longer = old
        var copy = old.market.listings[0]
        copy.id = old.market.nextListingID
        longer.market.listings.append(copy)
        longer.market.nextListingID += 1
        changes.append(longer)
        var cash = old
        cash.computerCash["cp-extra"] = 12.5
        cash.feesPaid += 3
        cash.seeded.toggle()
        cash.businessListings[7] = 9
        changes.append(cash)
        for next in changes {
            XCTAssertEqual(next.incrementalJSON(previous: old, previousJSON: oldJSON), JSONValue(encoding: next))
        }
    }
}
