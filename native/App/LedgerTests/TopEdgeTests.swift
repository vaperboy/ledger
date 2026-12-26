import XCTest
import SwiftUI
import UIKit
import Simulation
@testable import Ledger

@MainActor
final class TopEdgeTests: XCTestCase {
    private func brightness(_ image: CGImage, row: Int) -> Int {
        let wide: Int = image.width
        var data: [UInt8] = [UInt8](repeating: 0, count: wide)
        data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            guard let strip = image.cropping(to: CGRect(x: 0, y: row, width: wide, height: 1)) else { return }
            let context = CGContext(data: raw.baseAddress, width: wide, height: 1, bitsPerComponent: 8, bytesPerRow: wide,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(strip, in: CGRect(x: 0, y: 0, width: wide, height: 1))
        }
        let middle: ArraySlice<UInt8> = data[(wide / 10)..<(wide - wide / 10)]
        return middle.reduce(0) { (sum: Int, v: UInt8) -> Int in sum + Int(v) } / middle.count
    }

    func testABackdropStillLoadingDrawsNoLineAtItsTopEdge() throws {
        let rewards: [SeasonReward] = MBSkinCatalog.backgrounds
            .compactMap { (item: MBSkinItem) -> SeasonReward? in SeasonRewards.item(item.id) }
            .filter { (r: SeasonReward) -> Bool in !r.animated }
        XCTAssertFalse(rewards.isEmpty)
        for reward in rewards {
            let renderer = ImageRenderer(content: BackdropPicture(reward: reward, tall: true, moving: false).frame(width: 197, height: 401))
            renderer.scale = 1
            let image: CGImage = try XCTUnwrap(renderer.cgImage)
            XCTAssertLessThan(brightness(image, row: 0) - brightness(image, row: 3), 8, reward.id)
        }
    }

    func testNothingPaleShowsBehindASlidingHomeOrGroupPage() {
        for item in MBSkinCatalog.backgrounds {
            let shades: TabShades = TabShades(TabPalette(player: PlayerLook.forBackground(id: item.id)))
            XCTAssertLessThan(shades.behind.luminance, 0.1, item.id)
        }
    }

    private func stripes(_ image: CGImage) -> [Int] {
        let wide: Int = 393
        let tall: Int = 852
        var data: [UInt8] = [UInt8](repeating: 0, count: wide * tall)
        data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            let context = CGContext(data: raw.baseAddress, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            let scale: CGFloat = max(CGFloat(wide) / CGFloat(image.width), CGFloat(tall) / CGFloat(image.height))
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            context?.draw(image, in: CGRect(x: (CGFloat(wide) - size.width) / 2, y: (CGFloat(tall) - size.height) / 2, width: size.width, height: size.height))
        }
        return (4..<130).filter { (y: Int) -> Bool in
            let lit: Int = (0..<wide).filter { (x: Int) -> Bool in
                let here: Int = Int(data[y * wide + x])
                return here > 150 && here - Int(data[(y - 4) * wide + x]) > 60 && here - Int(data[(y + 4) * wide + x]) > 60
            }.count
            return lit * 100 > wide * 35
        }
    }

    func testNoBackdropPicturePaintsBrightLinesUnderTheStatusBar() throws {
        var looked: Int = 0
        for item in MBSkinCatalog.backgrounds {
            guard let reward = SeasonRewards.item(item.id), case .file(let url)? = CosmeticArt.tallSource(reward) else { continue }
            let image: CGImage = try XCTUnwrap(UIImage(contentsOfFile: url.path)?.cgImage)
            XCTAssertEqual(stripes(image), [], item.id)
            looked += 1
        }
        XCTAssertGreaterThan(looked, 0)
    }
}
