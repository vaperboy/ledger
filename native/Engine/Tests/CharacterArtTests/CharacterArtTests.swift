import XCTest
import Simulation
@testable import CharacterArt

final class CharacterArtTests: XCTestCase {
    private static let art = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent()
        .appendingPathComponent("../../../App/Ledger/Resources/Content/art/character").standardized

    private var manifest: CharacterManifest {
        CharacterManifest.decode(try! Data(contentsOf: Self.art.appendingPathComponent("characters.json")))!
    }

    private var numbers: [String: Any] {
        let url = Bundle.module.url(forResource: "reference", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }

    func testStackingOrderIsTheReference() {
        XCTAssertEqual(CharacterRules.stackOrder, numbers["stack"] as! [String])
    }

    func testHairColoursAreTheReference() {
        let wanted = numbers["hair_colours"] as! [String: [[Double]]]
        XCTAssertEqual(Set(wanted.keys), Set(CharacterRules.hairColourNames))
        for (name, stops) in wanted {
            let got = CharacterRules.hairColours[name]!.map { [Double($0.r), Double($0.g), Double($0.b)] }
            XCTAssertEqual(got, stops, name)
        }
    }

    func testPlacementMatchesTheReferenceForEveryPerson() {
        let art = manifest
        let people = numbers["people"] as! [String: [String: [Double]]]
        XCTAssertEqual(people.count, 18)
        for (person, entry) in people {
            for (item, wanted) in entry {
                let got: Affine? = item == "scarf" ? Placement.scarf(art, person: person)
                    : item.hasPrefix("glasses.") ? Placement.glasses(art, person: person, item: item)?.0
                    : item.hasPrefix("mask.") ? Placement.mask(art, person: person, item: item)
                    : Placement.hat(art, person: person, hat: item)
                guard let m = got else { XCTFail(person + " " + item); continue }
                for (a, b) in zip([m.a, m.b, m.tx, m.c, m.d, m.ty], wanted) {
                    XCTAssertEqual(a, b, accuracy: 0.05, person + " " + item)
                }
            }
        }
    }

    func testEveryPersonAndMoodIsPacked() {
        let art = manifest
        for person in Set((art.faces ?? [:]).values) {
            for mood in CharacterMood.allCases {
                XCTAssertTrue(art.has(person + "." + mood.rawValue), person + " " + mood.rawValue)
            }
        }
        for (name, box) in art.layers {
            XCTAssertEqual(box.count, 4, name)
            XCTAssertTrue(FileManager.default.fileExists(atPath: Self.art.appendingPathComponent(name + ".webp").path), name)
        }
    }

    func testEveryOldFaceHairAndOutfitStillShows() {
        let art = manifest
        let items = GoldCosmetics.everything.map { $0.item } + GoldCosmetics.retired.map { $0.item } + SeasonRewards.everything
        for n in 100..<124 { XCTAssertNotNil(art.faces?["face.\(n)"], "face \(n)") }
        for item in items where item.kind == .face { XCTAssertNotNil(art.faces?[item.id], item.id) }
        for item in items where item.kind == .hair && item.id != "hair.bald" {
            XCTAssertNotNil(art.hairLayer(String(item.id.dropFirst(5))), item.id)
        }
        let outfits = items.filter { $0.kind == .outfit }
        XCTAssertGreaterThan(outfits.count, 200)
        for item in outfits {
            XCTAssertTrue(art.isDrawn(item.id) || art.stand_in?[item.id].map(art.isDrawn) == true, item.id + " has neither a drawing nor a stand in")
        }
    }

    func testEveryDrawnOutfitHasACutForBothBodies() {
        let art = manifest
        for outfit in art.outfits.keys {
            for cut in ["f", "m"] { XCTAssertNotNil(art.outfitLayer(outfit, cut: cut), outfit + " " + cut) }
        }
    }

    func testHeadItemsAreDrawn() {
        let art = manifest
        XCTAssertEqual(art.head.count, 40)
        for (key, item) in art.head { XCTAssertTrue(art.has(item.layer), key) }
    }

    func testAScarfSitsOverLongHairThatTiesBack() {
        let art = manifest
        let tied = CharacterRecipe(person: "person.erik", hair: "hair.bun", scarf: "scarf.navy").slots(art)
        let loose = CharacterRecipe(person: "person.erik", hair: "hair.long", scarf: "scarf.navy").slots(art)
        XCTAssertGreaterThan(tied.firstIndex(of: "scarf")!, tied.firstIndex(of: "hair")!)
        XCTAssertLessThan(loose.firstIndex(of: "scarf")!, loose.firstIndex(of: "hair")!)
    }
}
