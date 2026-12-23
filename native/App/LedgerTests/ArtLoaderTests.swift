import XCTest
import UIKit
import SwiftUI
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

    func testSecondLoadComesFromCache() async throws {
        let source = ArtSource.file(try firstArtURL())
        _ = await ArtLoader.shared.image(source, pixels: 64, scale: 2)
        _ = await ArtLoader.shared.image(source, pixels: 64, scale: 2)
        XCTAssertNotNil(ArtLoader.shared.cached(source, pixels: 64))
    }
}
