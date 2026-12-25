import XCTest
import SwiftUI
import UIKit
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class MacShotFaultTests: XCTestCase {
    private func width<V: View>(_ view: V, at width: CGFloat) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000)).width
    }

    func testTheHairTabFitsTheNarrowestPhone() {
        let wardrobe: WardrobeSummary = WardrobeSummary.make(local: ProfileLocal.shared, season: SeasonModel.shared, avatars: AvatarModel.shared, cabinet: Cabinet(), look: AvatarLook())
        let hair = AvatarHairPicker(look: AvatarLook(), styles: wardrobe.hairStyles, colours: wardrobe.hairColours, onPick: { _ in })
        let face = AvatarFacePicker(look: AvatarLook(), skins: wardrobe.skins, faces: wardrobe.faces, onPick: { _ in })
        for screen: CGFloat in [320, 375, 402] {
            let room: CGFloat = screen - MB.Space.page * 2
            XCTAssertLessThanOrEqual(width(hair, at: room), room + 0.5, "hair at \(screen)")
            XCTAssertLessThanOrEqual(width(face, at: room), room + 0.5, "face at \(screen)")
        }
    }

    func testTheCoachLineHasItsOwnRoomWheneverItShows() {
        XCTAssertEqual(MBSpotlight.band(bubble: 56, top: 8, visible: false), 0)
        XCTAssertGreaterThanOrEqual(MBSpotlight.band(bubble: 56, top: 8, visible: true), 64)
    }
}
