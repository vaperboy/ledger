import XCTest

// Screens the first sets did not reach: World and online, the empire parts, the game over screen, the gallery and the paywall.
extension ScreenShotsTests {
    private func openTestRoute(_ route: String) {
        app.open(URL(string: "ledger://test/open?route=" + route)!)
    }

    // Back to the tab root with no popup up, so a route opens from Home.
    private func fromHome() {
        clearPopups()
        var n = 0
        while n < 4 && tapBack() {
            n += 1
            pause(0.4)
        }
    }

    func testI_WorldAndOnline() {
        letter = "I"
        for section in ["election", "president", "donate", "record"] {
            screen("world-" + section) {
                openTestRoute("world:" + section)
                return ok(has("world-app", wait: 4), "the World app did not open")
            }
        }
        page("profile-friends") {
            guard openApp("Profile") == nil else { return "the Profile app did not open" }
            return ok(seekID("profile-add-friend"), "no profile-add-friend link")
        }
        phoneApp("Auctions", "app-auctions")
        page("auctions-item") { inApp("no auction lot") { seek { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("auction-") } } }
        phoneApp("Admin", "app-admin")
    }

    func testJ_Empire() {
        letter = "J"
        screen("chain") {
            fromHome()
            openTestRoute("company:cafe")
            return ok(seekText("Open the chain"), "no chain card on the cafe")
        }
        screen("franchise") {
            fromHome()
            openTestRoute("company:gym")
            return ok(seekText("Franchis"), "no franchise entry on the gym")
        }
        screen("joint-venture") {
            fromHome()
            openTestRoute("company:bakery")
            return ok(seekText("Partners"), "no partners card on the bakery")
        }
        screen("contracts") {
            fromHome()
            openTestRoute("company:cafe:customers")
            return ok(seekText("Office coffee"), "no contract on the cafe")
        }
        screen("car-dealer") {
            fromHome()
            openTestRoute("company:cardealer:salesMarket")
            return nil
        }
    }

    func testK_GameOver() {
        letter = "K"
        screen("game-over", settle: 3) { ok(onScreenText("The ledger is closed") || has("game-over-start", wait: 6), "the game over screen did not show") }
        lower("game-over-lower", on: true, why: "")
    }

    func testL_GalleryAndPaywall() {
        letter = "L"
        screen("gallery") { ok(has("gallery-screen", wait: 6), "the gallery did not open") }
        screen("gallery-popups") { ok(tapID("gallery-section-popups", wait: 2), "no Popups section") }
        popup("paywall") {
            openTestRoute("paywall")
            return nil
        }
    }

    func testS9_RewardsAndStore() {
        letter = "S"
        screen("S9-store-top") { fromHome(); openTestRoute("store"); return ok(has("tab-Store", wait: 4), "the Store tab did not show") }
        screen("S9-cabinet") { openTestRoute("cabinet"); return nil }
        screen("S9-wardrobe") { openTestRoute("customise"); return nil }
        screen("S9-season") { openTestRoute("seasonPass"); return nil }
        screen("S9-claim") { openTestRoute("gallery:s9"); return ok(tapID("gallery-s9-claim", wait: 4), "no claim entry") }
    }
}
