import XCTest
import Businesses
import Production
import Simulation
@testable import Ledger

@MainActor
final class ListingPictureTests: XCTestCase {
    private func exists(_ source: ArtSource?) -> Bool {
        switch source {
        case .file(let url): return FileManager.default.fileExists(atPath: url.path)
        case .catalogue(let name): return ArtCatalogue.has(name)
        default: return false
        }
    }

    private func engine() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
    }

    func testEveryArtifactAndCardHasItsOwnPictureAndBackdrop() {
        for def in ArtifactCatalog.defs {
            let item = ArtifactItem(defID: def.id, serial: 1)
            XCTAssertTrue(exists(AuctionPicture.art(item)), "artifact " + def.id)
            XCTAssertTrue(exists(AuctionPicture.backdrop(item)), "backdrop of " + def.id)
        }
        for card in CardCatalog.everything {
            XCTAssertTrue(exists(AuctionPicture.art(ArtifactItem(defID: card.id, serial: 1))), "card " + card.id)
        }
    }

    func testEveryMachineAndVehicleHasAPicture() throws {
        let catalog = try engine().data.catalog
        for trade in catalog.all {
            for spec in trade.allEquipment {
                XCTAssertTrue(exists(MarketPhoto.engineEquipment(family: spec.id, trade: trade.id, isVehicle: spec.vehicleModels != nil, seed: "1")), "equipment " + trade.id + "." + spec.id)
                XCTAssertTrue(exists(MarketPhoto.player(kind: "equipment", family: spec.id, ref: spec.id, seed: "1")), "player equipment " + spec.id)
            }
        }
        for model in catalog.tables.raw["VEH_CLASS"].object.keys {
            XCTAssertTrue(exists(MarketPhoto.engineEquipment(family: model, isVehicle: true, seed: "1")), "vehicle " + model)
        }
    }

    func testACarWashMachineIsNotShownAsAHairBasin() {
        XCTAssertEqual(MarketPhoto.engineEquipment(family: "wash", trade: "carclean", isVehicle: false, seed: "1"), ArtAsset.source("equipment.carclean.wash"))
    }

    func testEveryLuxuryItemHasItsOwnPicture() {
        for category in Luxury.categories {
            for item in category.items {
                XCTAssertTrue(exists(ArtLibrary.luxurySource(itemID: item.id)), "luxury " + item.id)
            }
        }
    }

    func testALuxuryCarListedByAPlayerShowsThatCar() {
        for item in Luxury.categories.filter({ $0.id == "cars" }).flatMap(\.items) {
            XCTAssertEqual(MarketPhoto.player(kind: "car", family: item.id, ref: item.id, seed: "x"), ArtLibrary.luxurySource(itemID: item.id), item.id)
        }
    }

    func testAPlayersVehicleShowsAVehicleOfItsKind() {
        let cells: [String: [String]] = ["boat": ["ship_s", "ship_l", "ferry"], "plane": ["plane_s"]]
        for (kind, wanted) in cells {
            for seed in 1...6 {
                let shown = MarketPhoto.player(kind: kind, family: kind.capitalized, ref: "", seed: String(seed))
                XCTAssertTrue(wanted.map { ArtLibrary.cellSource(.items, $0) }.contains(shown), kind)
            }
        }
    }

    func testPlacesPlotsAndBusinessesHaveAPicture() {
        for title in ["House", "Office", "Shop", "Kitchen", "Factory", "Warehouse", "Hotel", "Clinic", "Gym", "Plot"] {
            for seed in 1...12 {
                XCTAssertTrue(exists(TradePicture.premises(title: title, seed: String(seed))), title)
                XCTAssertTrue(exists(MarketPhoto.business(seed: String(seed))), "business")
            }
        }
    }
}

extension ListingPictureTests {
    func testEveryTradeGoodAndMaterialHasAPicture() throws {
        let goods = try ProductionCatalogue.bundled().goods
        XCTAssertFalse(goods.isEmpty)
        for good in goods {
            let keys: [String] = MarketPhoto.goodProducts[good.id.rawValue] ?? ProductArt.keys(tradeID: "", name: good.name, brand: "")
            let source: ArtSource? = ArtLibrary.productSource(keys)
            var found = false
            switch source {
            case .file(let url): found = FileManager.default.fileExists(atPath: url.path)
            case .catalogue(let name): found = ArtCatalogue.has(name)
            default: found = false
            }
            XCTAssertTrue(found, (good.construction ? "material " : "good ") + good.id.rawValue)
        }
    }
}
