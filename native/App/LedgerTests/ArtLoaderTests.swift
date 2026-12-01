import XCTest
import UIKit
@testable import Ledger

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

    func testSecondLoadComesFromCache() async throws {
        let source = ArtSource.file(try firstArtURL())
        _ = await ArtLoader.shared.image(source, pixels: 64, scale: 2)
        _ = await ArtLoader.shared.image(source, pixels: 64, scale: 2)
        XCTAssertNotNil(ArtLoader.shared.cached(source, pixels: 64))
    }
}
