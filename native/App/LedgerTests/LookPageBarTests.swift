import XCTest
import SwiftUI
import UIKit
@testable import Ledger

@MainActor
final class LookPageBarTests: XCTestCase {
    private final class Seen {
        var backing: Color?
        var palette: TabPalette?
    }

    func testALookPageHandsTheBarAndItsFadeThePageColours() async throws {
        let seen = Seen()
        let page = NavigationStack {
            LookPage(title: "Partners") { Text("Row") }
        }
        .onPreferenceChange(MBBarBackingKey.self) { (now: Color?) in
            MainActor.assumeIsolated { seen.backing = now }
        }
        .onPreferenceChange(TabPaletteKey.self) { (now: TabPalette?) in
            MainActor.assumeIsolated { seen.palette = now }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<40 where seen.backing == nil || seen.palette == nil {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        XCTAssertEqual(seen.backing, look.ground)
        XCTAssertEqual(seen.palette, TabPalette(player: look))
    }
}
