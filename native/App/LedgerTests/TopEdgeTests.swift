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
}
