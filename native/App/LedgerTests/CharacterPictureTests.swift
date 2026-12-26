import XCTest
import UIKit
import CharacterArt
@testable import Ledger

@MainActor
final class CharacterPictureTests: XCTestCase {
    private let cases: [(Int, CharacterRecipe)] = [
        (0, CharacterRecipe(person: "person.arjun", outfit: "outfit.shirt", hair: "hair.afro", hairColour: "auburn", hat: "hat.sunhat")),
        (2, CharacterRecipe(person: "person.priya", mood: .worried, outfit: "outfit.s1.cash", hair: "hair.side", hairColour: "auburn", glasses: "glasses.round", hat: "hat.chef")),
        (4, CharacterRecipe(person: "person.eleni", outfit: "outfit.s1.brass", hair: "hair.bob", hairColour: "grey", glasses: "glasses.square")),
        (7, CharacterRecipe(person: "person.young", outfit: "outfit.s1.walnut", hair: "hair.bun", hairColour: "brown", beard: true, scarf: "scarf.navy")),
        (9, CharacterRecipe(person: "person.mei", mood: .smile, outfit: "outfit.s1.pennant", hair: "hair.curly", hairColour: "blond", neck: "neck.chain")),
        (11, CharacterRecipe(person: "person.kofi", mood: .proud, outfit: "outfit.cableknit", hair: "hair.swept", hairColour: "teal", mask: "mask.silver")),
        (12, CharacterRecipe(person: "person.arjun", mood: .proud, outfit: "outfit.pinstripe", hair: "hair.waves", hairColour: "chestnut", hat: "hat.fedora")),
        (16, CharacterRecipe(person: "person.man", mood: .worried, outfit: "outfit.vest", hair: "hair.buzz", hairColour: "grey", beard: true, mask: "mask.feather")),
    ]

    private let size = CGSize(width: 256, height: 282)

    private func flat(_ image: UIImage) -> (picture: UIImage, pixels: [UInt8]) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 239 / 255, green: 225 / 255, blue: 206 / 255, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        var pixels = [UInt8](repeating: 0, count: 256 * 282 * 4)
        pixels.withUnsafeMutableBytes { raw in
            let context = CharacterPictures.context(raw.baseAddress, 256, 282)
            if let drawn = picture.cgImage { context?.draw(drawn, in: CGRect(origin: .zero, size: size)) }
        }
        return (picture, pixels)
    }

    func testTheAppDrawsWhatTheReferenceDraws() throws {
        var rows: [(UIImage, UIImage)] = []
        for (index, recipe) in cases {
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "character-ref-\(index)", withExtension: "png"), "\(index)")
            let wanted = flat(try XCTUnwrap(UIImage(contentsOfFile: url.path)))
            let drawn = flat(try XCTUnwrap(CharacterPictures.composed(recipe, scale: 0.25), recipe.person))
            var difference = 0
            for i in stride(from: 0, to: wanted.pixels.count, by: 4) {
                difference += max(abs(Int(wanted.pixels[i]) - Int(drawn.pixels[i])), abs(Int(wanted.pixels[i + 1]) - Int(drawn.pixels[i + 1])),
                                  abs(Int(wanted.pixels[i + 2]) - Int(drawn.pixels[i + 2])))
            }
            XCTAssertLessThan(Double(difference) / Double(256 * 282), 6, "\(index) \(recipe.person)")
            rows.append((wanted.picture, drawn.picture))
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: size.width * 4, height: size.height * 4), format: format).image { _ in
            for (n, row) in rows.enumerated() {
                let at = CGPoint(x: CGFloat(n % 2) * size.width * 2, y: CGFloat(n / 2) * size.height)
                row.0.draw(at: at)
                row.1.draw(at: CGPoint(x: at.x + size.width, y: at.y))
            }
        }
        keep(sheet, "ax-characters-reference-and-app.png")
    }

    func testEveryPlaceSizeIsDrawn() throws {
        var look = AvatarLook()
        look.wear = ["glasses.round", "hat.cap"]
        let recipe = try XCTUnwrap(CharacterLibrary.recipe(look, mood: .proud))
        let head = try XCTUnwrap(CharacterPictures.head(recipe, pixels: 132, scale: 3, backdrop: UIColor.darkGray.cgColor))
        let body = try XCTUnwrap(CharacterPictures.body(recipe, pixelWidth: 900, scale: 3))
        XCTAssertEqual(head.cgImage?.width, 132)
        XCTAssertEqual(body.cgImage?.width, 900)
        keep(head, "ax-characters-head.png")
        keep(body, "ax-characters-body.png")
    }

    private func keep(_ image: UIImage, _ name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
