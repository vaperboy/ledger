import XCTest
import GameCore
@testable import Simulation

final class MacShotFaultTests: XCTestCase {
    func testFaceNamesAreNeverASkinColourOrANumber() {
        let skins: [String] = GoldCosmetics.all.filter { $0.item.kind == .skin }.map { $0.item.title.lowercased() }
        let faces = GoldCosmetics.all.filter { $0.item.id.hasPrefix("face.1") && $0.item.id.count == 8 }
        XCTAssertEqual(faces.count, 24)
        for face in faces {
            let title: String = face.item.title.lowercased()
            XCTAssertNil(title.rangeOfCharacter(from: .decimalDigits), "\(face.item.id) is called \(face.item.title)")
            XCTAssertFalse(skins.contains { title.contains($0) }, "\(face.item.id) is called \(face.item.title)")
        }
        XCTAssertEqual(Set(faces.map { $0.item.title }).count, faces.count)
    }
}
