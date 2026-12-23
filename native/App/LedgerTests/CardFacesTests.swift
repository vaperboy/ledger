import XCTest
@testable import Ledger

@MainActor
final class CardFacesTests: XCTestCase {
    private var hues: [String] { [""] + EmblemCatalog.families.keys.sorted() }
    private var trades: [String] { [""] + EmblemCatalog.trades.keys.sorted() }

    private func reads(_ ink: UInt32, _ back: UInt32, _ what: String) {
        XCTAssertGreaterThanOrEqual(LookContrast.ratio(ink, back), LookContrast.reading, what)
    }

    func testEveryCompanyColourReadsOnItsOwnPage() {
        for hue in hues {
            for trade in trades {
                let p: CompanyPalette = CompanyPalette.of(hue: hue, tradeID: trade)
                let name: String = "hue \(hue) trade \(trade)"
                let surface: UInt32 = EmblemCatalog.mix(p.ground, LookContrast.white, 0.08)
                let selected: UInt32 = EmblemCatalog.mix(p.ground, LookContrast.white, 0.16)
                for back in [p.ground, surface, selected] {
                    reads(LookContrast.white, back, name + " white")
                    reads(0xD5D9E4, back, name + " soft")
                    reads(p.gain, back, name + " gain")
                    reads(p.loss, back, name + " loss")
                }
                reads(p.accent, p.ground, name + " accent")
                reads(p.accent, surface, name + " accent on surface")
                reads(p.accentInk, p.accent, name + " accent ink")
                reads(LookContrast.white, p.top, name + " top")
                reads(LookContrast.white, p.bottom, name + " bottom")
            }
        }
    }

    func testAPlateOfAnyBrightnessCarriesAReadableName() {
        let steps: [Double] = stride(from: 0.0, through: 1.0, by: 0.05).map { (v: Double) -> Double in v }
        for low in steps {
            for high in steps where high >= low {
                let ink: LookContrast.PlateInk = LookContrast.plateInk(low: low, high: high)
                let text: Double = ink.dark ? LookContrast.luminance(LookContrast.darkInk) : 1
                for back in [low, high] {
                    let under: Double = LookContrast.veiled(back, veil: ink.dark ? 1 : 0, alpha: ink.scrim)
                    XCTAssertGreaterThanOrEqual(LookContrast.ratio(text, under), LookContrast.reading, "\(low) \(high) \(back)")
                }
            }
        }
    }

    func testANameShrinksToTheLimitThenWraps() {
        let measure: (CGFloat) -> CGFloat = { (size: CGFloat) -> CGFloat in size * 10 }
        XCTAssertEqual(NameFit.fit(width: 300, base: 20, floor: 14, measure: measure), NameFit(size: 20, lines: 1))
        XCTAssertEqual(NameFit.fit(width: 170, base: 20, floor: 14, measure: measure), NameFit(size: 17, lines: 1))
        XCTAssertEqual(NameFit.fit(width: 100, base: 20, floor: 14, measure: measure), NameFit(size: 14, lines: 2))
    }

    func testEveryTradeHasAFallbackBackdropPicture() {
        for trade in trades {
            XCTAssertNotNil(ArtAsset.source(CompanyBackdrop.fallbackStem(tradeID: trade)), trade)
        }
    }
}
