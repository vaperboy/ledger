import XCTest

extension ScreenShotsTests {
    func testM_Identity() {
        letter = "M"
        screen("colour") { ok(has("gallery-screen", wait: 6), "the gallery did not open") }
        screen("type") { ok(tapID("gallery-section-type", wait: 2), "no Type section") }
        screen("surfaces") { ok(tapID("gallery-section-surfaces", wait: 2), "no Surfaces section") }
        screen("components-buttons") {
            ok(tapID("gallery-section-components", wait: 2) && seekID("gallery-comp-buttons"), "no buttons block")
        }
        screen("components-chips") { ok(seekID("gallery-comp-chips"), "no chips block") }
        screen("components-header") { ok(seekID("gallery-comp-header"), "no header block") }
        screen("components-controls") { ok(seekID("gallery-comp-controls"), "no controls block") }
        screen("components-people") { ok(seekID("gallery-comp-people"), "no people block") }
        screen("components-charts") { ok(seekID("gallery-comp-charts"), "no charts block") }
        screen("components-states") { ok(seekID("gallery-comp-states"), "no states block") }
        screen("components-icons") { ok(seekID("gallery-comp-icons"), "no icons block") }
        screen("haptics") { ok(tapID("gallery-section-haptics", wait: 2), "no Haptics section") }
        screen("sounds") { ok(tapID("gallery-section-sounds", wait: 2), "no Sounds section") }
        screen("paintings") { ok(tapID("gallery-section-paintings", wait: 2), "no Paintings section") }
    }

    func testN_IdentityLarge() {
        letter = "N"
        screen("type-ax") { ok(has("gallery-screen", wait: 6) && tapID("gallery-section-type", wait: 2), "the Type page did not open") }
        screen("home-ax") {
            app.open(URL(string: "ledger://test/open?route=home")!)
            return ok(has("next-day", wait: 6), "Home did not open")
        }
    }
}
