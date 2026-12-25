import XCTest
import UIKit
import SwiftUI
import Simulation
@testable import Ledger

private final class SeenPhase {
    var shown: Bool?
    func note(_ phase: ArtPhase) { shown = phase.image != nil }
}

final class ArtLoaderTests: XCTestCase {
    private func firstArtURL() throws -> URL {
        let root = try XCTUnwrap(Bundle.main.resourcePath) + "/Content/art"
        let names = try FileManager.default.contentsOfDirectory(atPath: root)
        let name = try XCTUnwrap(names.first { ["webp", "png", "jpg", "jpeg"].contains(($0 as NSString).pathExtension) })
        return URL(fileURLWithPath: root + "/" + name)
    }

    func testIndexFindsKnownStemAndRejectsUnknown() throws {
        let url = try firstArtURL()
        let stem = url.deletingPathExtension().lastPathComponent
        XCTAssertNotNil(ArtIndex.url(stem))
        XCTAssertNil(ArtIndex.url("no.such.picture"))
    }

    func testDecodeStaysWithinMaxPixel() throws {
        let image = try XCTUnwrap(ArtLoader.decode(try firstArtURL(), maxPixel: 96))
        XCTAssertLessThanOrEqual(max(image.width, image.height), 96)
    }

    func testBucketRoundsUpToMultipleOf32() {
        XCTAssertEqual(ArtLoader.bucket(points: CGSize(width: 44, height: 44), scale: 3), 160)
    }

    @MainActor
    func testAShownPictureStaysWhenTheMemoryIsFreed() async throws {
        let source = ArtSource.file(try firstArtURL())
        let size = CGSize(width: 40, height: 40)
        _ = await ArtLoader.shared.image(source, pixels: ArtLoader.bucket(points: size, scale: 2), scale: 2)
        let seen = SeenPhase()
        func picture(_ turn: Int) -> AnyView {
            AnyView(ArtLoaded(source: source, size: size) { (phase: ArtPhase) in
                let _ = seen.note(phase)
                Text("\(turn)")
            }.environment(\.displayScale, 2))
        }
        let host = UIHostingController(rootView: picture(0))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(seen.shown, true)
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        XCTAssertNil(ArtLoader.shared.cached(source, pixels: ArtLoader.bucket(points: size, scale: 2)))
        seen.shown = nil
        host.rootView = picture(1)
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(seen.shown, true)
        window.isHidden = true
    }

    @MainActor
    func testABackdropStartsLoadingWithNothingCached() async throws {
        let reward: SeasonReward = try XCTUnwrap(SeasonRewards.item("screen.skylinewindows"))
        let source = try XCTUnwrap(CosmeticArt.tallSource(reward) ?? CosmeticArt.source(reward))
        let size = CGSize(width: 397, height: 801)
        let pixels = ArtLoader.bucket(points: BackdropPicture.decodeSize(size), scale: 2)
        XCTAssertNil(ArtLoader.shared.cached(source, pixels: pixels))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        let picture = BackdropPicture(reward: reward, tall: true, moving: false)
            .frame(width: size.width, height: size.height)
            .environment(\.displayScale, 2)
        window.rootViewController = UIHostingController(rootView: picture.ignoresSafeArea())
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<100 where ArtLoader.shared.cached(source, pixels: pixels) == nil {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertNotNil(ArtLoader.shared.cached(source, pixels: pixels))
    }

    @MainActor
    func testScreenBackgroundStandInsDoNotAllLookAlike() {
        let ids: [String] = ["screen.skylinewindows", "screen.library", "screen.brickloft", "screen.lilacalcove"]
        let drawn: [UInt32] = ids.compactMap { SeasonRewards.item($0) }.map { BackdropFallback(reward: $0).tint }
        XCTAssertEqual(drawn.count, ids.count)
        XCTAssertEqual(Set(drawn).count, ids.count)
    }

    func testSecondLoadComesFromCache() async throws {
        let source = ArtSource.file(try firstArtURL())
        _ = await ArtLoader.shared.image(source, pixels: 64, scale: 2)
        _ = await ArtLoader.shared.image(source, pixels: 64, scale: 2)
        XCTAssertNotNil(ArtLoader.shared.cached(source, pixels: 64))
    }
}
