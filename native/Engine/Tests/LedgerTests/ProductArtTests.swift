import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ProductArtTests: XCTestCase {
    static let native: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let cells: URL = native.appendingPathComponent("App/Ledger/Resources/art/cells")
    static let resources: URL = native.appendingPathComponent("Engine/Sources/Businesses/Resources")
    static let catalogues: [String] = ["itemcatalog", "retail_items", "food_recipes", "appointment_services", "professional_services",
                                       "transport_services", "industrial_items", "venue_items", "rental_units"]

    func manifest() throws -> [String: String] {
        let data = try Data(contentsOf: Self.cells.appendingPathComponent("products/manifest.json"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cells = try XCTUnwrap(root["cells"] as? [String: [String: String]])
        return cells.compactMapValues { $0["file"] }
    }

    func picture(_ keys: [String], _ manifest: [String: String]) -> String? {
        keys.lazy.compactMap { manifest[$0] }.first
    }

    func catalogueNames() throws -> [(trade: String, name: String)] {
        var out: [(trade: String, name: String)] = []
        func walk(_ node: Any, _ trade: String) {
            if let d = node as? [String: Any] {
                if let n = d["n"] as? String { out.append((trade, n)) }
                for v in d.values { walk(v, trade) }
            } else if let a = node as? [Any] {
                for v in a { walk(v, trade) }
            }
        }
        for file in Self.catalogues {
            let data = try Data(contentsOf: Self.resources.appendingPathComponent(file + ".json"))
            let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let trades = try XCTUnwrap(root["trades"] as? [String: Any])
            for (trade, node) in trades { walk(node, trade) }
        }
        return out
    }

    func testSlugMatchesTheArtKeys() {
        XCTAssertEqual(ProductArt.slug("Kids' cut"), "kids_cut")
        XCTAssertEqual(ProductArt.slug("Lesson 1:1"), "lesson_1_1")
        XCTAssertEqual(ProductArt.slug("Kegs to pubs (30 L)"), "kegs_to_pubs_30_l")
        XCTAssertEqual(ProductArt.keys(tradeID: "cafe", name: "Oakley signature blend", brand: "Oakley"), ["cafe.signature_blend", "signature_blend"])
        XCTAssertEqual(ProductArt.keys(tradeID: "cafe", name: "Own label", brand: ""), ["cafe.own_label", "own_label"])
    }

    func testEveryManifestPictureIsBundled() throws {
        let m = try manifest()
        XCTAssertGreaterThan(m.count, 700)
        for (key, file) in m {
            XCTAssertTrue(FileManager.default.fileExists(atPath: Self.cells.appendingPathComponent(file).path), "\(key) -> \(file)")
        }
    }

    func testEveryGoodHasAPictureAndNewGoodsHaveTheirOwnFile() throws {
        let m = try manifest()
        let kit = try String(contentsOf: Self.native.appendingPathComponent("App/Ledger/Features/Suppliers/SupplierKit.swift"), encoding: .utf8)
        func block(_ start: String, _ end: String) throws -> String {
            let from = try XCTUnwrap(kit.range(of: start))
            let to = try XCTUnwrap(kit.range(of: end, range: from.upperBound..<kit.endIndex))
            return String(kit[from.upperBound..<to.lowerBound])
        }
        func quoted(_ text: String) -> [String] {
            text.components(separatedBy: "\"").enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
        }
        let own = Set(quoted(try block("static let own: Set<String> = [", "]")))
        let pairs = quoted(try block("private static let cells: [String: String] = [", "    ]"))
        var shared: [String: String] = [:]
        for i in stride(from: 0, to: pairs.count - 1, by: 2) { shared[pairs[i]] = pairs[i + 1] }
        let data = try Data(contentsOf: Self.native.appendingPathComponent("Engine/Sources/Production/Resources/production.json"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let goods = try XCTUnwrap(root["goods"] as? [[String: Any]]).compactMap { $0["id"] as? String }
        XCTAssertEqual(own.count, 16)
        for good in own {
            XCTAssertTrue(goods.contains(good), good)
            XCTAssertEqual(m["good_" + good], "products/good_" + good + ".jpg", good)
        }
        for good in goods {
            let keys = own.contains(good) ? ["good_" + good] : [shared[good] ?? good, good]
            XCTAssertNotNil(picture(keys, m), good)
        }
    }

    func testEverySellableProductInEveryTradeHasAPicture() throws {
        let m = try manifest()
        var missing: Set<String> = []
        var checked = 0
        for (trade, name) in try catalogueNames() {
            checked += 1
            if picture(ProductArt.keys(tradeID: trade, name: name, brand: ""), m) == nil { missing.insert(trade + ": " + name) }
        }
        let base = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        for tid in base.data.catalog.trades.keys.sorted() {
            let bd = try XCTUnwrap(base.data.catalog[tid])
            var e = base
            e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
            guard case .success(let id) = e.startCompany(tradeID: tid, cityID: e.state.player.cityID, allowRetired: true), let co = e.state.company(id) else { continue }
            var names: [String] = e.salesItems(companyID: id).map(\.name)
            for svc in [false, true] { names += NewItemOptions.list(e.state, companyID: id, isService: svc, data: e.data).options.map(\.name) }
            names += e.retailAddableItems(companyID: id).map(\.name)
            for name in names {
                checked += 1
                if picture(ProductArt.keys(co, name: name), m) == nil { missing.insert(tid + ": " + name) }
            }
        }
        XCTAssertGreaterThan(checked, 900)
        XCTAssertEqual(missing.sorted(), [])
    }

    static let addedTrades: [String] = ["pharmacy", "optician", "vet", "nursery", "carehome", "florist", "butcher", "bookshop", "jeweller", "bikeshop",
                                        "phonerepair", "pub", "icecream", "cinema", "theatre", "recycling", "moving", "solar", "printer"]

    func testEveryAddedTradeHasItsCoverProductAndEquipmentPictures() throws {
        let m = try manifest()
        let art = Self.native.appendingPathComponent("App/Ledger/Resources/Content/art")
        let files = Set(try FileManager.default.contentsOfDirectory(atPath: art.path).map { ($0 as NSString).deletingPathExtension })
        let data = try GameData.bundled()
        let names = try catalogueNames()
        for id in Self.addedTrades {
            let trade = try XCTUnwrap(data.catalog[id], id)
            XCTAssertTrue(files.contains("trade." + id), "cover " + id)
            XCTAssertFalse(trade.allEquipment.isEmpty, id)
            for item in trade.allEquipment {
                XCTAssertTrue(files.contains("equipment." + item.id), id + " equipment " + item.id)
            }
            let own = names.filter { $0.trade == id }
            XCTAssertFalse(own.isEmpty, id)
            for entry in own {
                let file = picture(ProductArt.keys(tradeID: id, name: entry.name, brand: ""), m)
                XCTAssertTrue(file.map { FileManager.default.fileExists(atPath: Self.cells.appendingPathComponent($0).path) } ?? false, id + " product " + entry.name)
            }
        }
    }
}
