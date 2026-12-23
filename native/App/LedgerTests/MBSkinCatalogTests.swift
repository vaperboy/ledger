import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class MBSkinCatalogTests: XCTestCase {
    func testSilverIsRareAndLevelTwenty() {
        let item = MBSkinCatalog.item("card.silver")
        XCTAssertEqual(item?.rarity, .rare)
        XCTAssertEqual(item?.source, .level(20))
    }

    func testNilSkinIsStandard() {
        XCTAssertEqual(MBSkinCatalog.skin(nil), MBBankCardSkin.standard)
    }

    func testUnknownBackgroundIsDefault() {
        XCTAssertEqual(MBSkinCatalog.background("unknown").id, "screen.default")
    }

    func testThePlacePicturesShowTheirTopInASample() {
        XCTAssertEqual(CosmeticArt.sampleCrop(itemID: "screen.marblelobby"), .top)
        XCTAssertEqual(CosmeticArt.sampleCrop(itemID: "screen.library"), .center)
    }

    func testEveryArtKeyResolves() {
        for item in MBSkinCatalog.cards + MBSkinCatalog.backgrounds {
            guard case .file(let name)? = item.art else { continue }
            XCTAssertNotNil(ArtAsset.source(name), item.id)
        }
    }

    func testSeasonUnlockLineNamesTierAndPremium() {
        let item = MBSkinItem(id: "screen.dawn", kind: .screenBackground, title: "Dawn", rarity: .common,
                              source: .season(number: 1, tier: 5, premium: true), art: nil, theme: nil)
        XCTAssertEqual(MBSkinCatalog.unlockLine(item, level: 1, ownsPass: false), "Season Pass season 1, tier 5 (premium)")
    }
}
