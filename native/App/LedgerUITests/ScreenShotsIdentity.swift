import XCTest

extension ScreenShotsTests {
    private func galleryPage(_ section: String) -> Bool {
        openFromHome("gallery:" + section)
        return has("gallery-screen", wait: 6)
    }

    func testQ_Identity() {
        letter = "Q"
        for section in ["colour", "type", "surfaces"] {
            screen(section) { ok(galleryPage(section), "the gallery did not open") }
        }
        screen("components-buttons") { ok(galleryPage("components") && seekID("gallery-comp-buttons", drags: 14), "no buttons block") }
        for part in ["chips", "header", "controls", "people", "charts", "states", "icons"] {
            screen("components-" + part) { ok(seekID("gallery-comp-" + part, drags: 14), "no \(part) block") }
        }
        for section in ["haptics", "sounds", "paintings"] {
            screen(section) { ok(galleryPage(section), "the gallery did not open") }
        }
    }

    func testN_IdentityLarge() {
        letter = "N"
        screen("type-ax") { ok(galleryPage("type"), "the Type page did not open") }
        screen("home-ax") {
            openFromHome("home")
            return ok(has("next-day", wait: 6), "Home did not open")
        }
    }
}
