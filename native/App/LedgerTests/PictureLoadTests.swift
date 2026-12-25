import XCTest
import SwiftUI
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

    func testASmallPictureIsNotDecodedAtTheSizeOfTheScreen() {
        XCTAssertEqual(PictureFill.decodeSize(CGSize(width: 64, height: 64)).width, 128)
        XCTAssertEqual(PictureFill.decodeSize(CGSize(width: 300, height: 120)).width, 430)
        XCTAssertEqual(PictureFill.decodeSize(CGSize(width: 390, height: 844)).width, 844)
        XCTAssertEqual(PictureFill.decodeSize(.zero).width, 430)
    }
}
