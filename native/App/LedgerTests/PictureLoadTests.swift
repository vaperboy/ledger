import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class PictureLoadTests: XCTestCase {
    func testAContainedPictureStartsLoadingWithNothingCached() async throws {
        let source = try XCTUnwrap(MBArt.source(.file("trade.gym")))
        let side: CGFloat = 331
        let pixels = ArtLoader.bucket(points: CGSize(width: side, height: side), scale: 3)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        window.rootViewController = UIHostingController(rootView: PictureContain(source: source, side: side).environment(\.displayScale, 3))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<100 where ArtLoader.shared.cached(source, pixels: pixels) == nil {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertNotNil(ArtLoader.shared.cached(source, pixels: pixels))
    }

    func testABackdropStartsLoadingWithNothingCached() async throws {
        for (id, tall) in [("gold.backdrop.brickloft", false), ("screen.brickloft", true), ("screen.skylinewindows", true)] {
            let reward = try XCTUnwrap(SeasonRewards.item(id), id)
            let source = try XCTUnwrap(tall ? CosmeticArt.tallSource(reward) ?? CosmeticArt.source(reward) : CosmeticArt.source(reward), id)
            let size = CGSize(width: 337, height: 701)
            let decoded = reward.kind == .screenBackground ? PictureFill.tallDecodeSize(size) : PictureFill.decodeSize(size)
            let pixels = ArtLoader.bucket(points: decoded, scale: 3)
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.rootViewController = UIHostingController(rootView: BackdropPicture(reward: reward, tall: tall, moving: false)
                .frame(width: size.width, height: size.height).ignoresSafeArea().environment(\.displayScale, 3))
            window.makeKeyAndVisible()
            for _ in 0..<100 where ArtLoader.shared.cached(source, pixels: pixels) == nil {
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            window.isHidden = true
            XCTAssertNotNil(ArtLoader.shared.cached(source, pixels: pixels), id)
        }
    }

    func testEveryBackdropHasItsPaintedPicture() {
        let sold: [SeasonReward] = GoldCosmetics.all.map(\.item).filter { $0.kind == .backdrop || $0.kind == .screenBackground }
        XCTAssertGreaterThan(sold.count, 30)
        XCTAssertEqual(sold.filter { CosmeticArt.source($0) == nil && CosmeticArt.tallSource($0) == nil }.map(\.id), [])
    }

    func testEveryScreenBackgroundHasATallPictureOfItsOwn() {
        let wideOnly: Set<String> = ["screen.velvetvault", "screen.aurorapeaks"]
        let grounds: [SeasonReward] = MBSkinCatalog.backgrounds
            .filter { $0.id != MBSkinCatalog.defaultBackground.id && !wideOnly.contains($0.id) }
            .compactMap { SeasonRewards.item($0.id) }
        XCTAssertEqual(grounds.count, MBSkinCatalog.backgrounds.count - wideOnly.count - 1)
        XCTAssertEqual(grounds.filter { CosmeticArt.tallSource($0) == nil }.map(\.id), [])
        XCTAssertEqual(Set(grounds.compactMap { CosmeticArt.tallStem($0) }).count, grounds.count)
        XCTAssertEqual(grounds.filter { CosmeticArt.source($0) != CosmeticArt.tallSource($0) }.map(\.id), [])
    }

    func testASmallPictureIsNotDecodedAtTheSizeOfTheScreen() {
        XCTAssertEqual(PictureFill.decodeSize(CGSize(width: 64, height: 64)).width, 128)
        XCTAssertEqual(PictureFill.decodeSize(CGSize(width: 300, height: 120)).width, 430)
        XCTAssertEqual(PictureFill.decodeSize(CGSize(width: 390, height: 844)).width, 844)
        XCTAssertEqual(PictureFill.decodeSize(.zero).width, 430)
    }
}
