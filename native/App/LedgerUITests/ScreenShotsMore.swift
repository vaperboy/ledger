import XCTest

extension ScreenShotsTests {
    private func openTestRoute(_ route: String) {
        app.open(URL(string: "ledger://test/open?route=" + route)!)
    }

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
        phoneApp("Marketplace", "app-auctions", tab: "Auctions")
        page("auctions-item") { inApp("no auction lot") { seek { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("auction-") } } }
        phoneApp("Admin", "app-admin")
    }

    func testJ_Empire() {
        letter = "J"
        screen("locations") {
            fromHome()
            openTestRoute("entity:trade:cafe")
            return ok(seekText("ocation"), "no locations card on the cafe")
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
        screen("game-over", settle: 3) { ok(has("game-over-cause-0", wait: 6) && has("game-over-start"), "the game over screen did not show its causes and the start over button") }
        screen("game-over-restarted", settle: 3) {
            guard tapID("game-over-start", wait: 2) else { return "no Start over button" }
            return ok(!has("game-over-start", wait: 12), "the game over screen stayed after Start over")
        }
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
        screen("S9-shelf") { openTestRoute("shelf"); return nil }
        screen("S9-wardrobe") { openTestRoute("customise"); return nil }
        screen("S9-season") { openTestRoute("seasonPass"); return nil }
        screen("S9-claim") { openTestRoute("gallery:s9"); return ok(tapID("gallery-s9-claim", wait: 4), "no claim entry") }
    }

    func testS11_Online() {
        letter = "S"
        screen("S11-friends-stale") { openTestRoute("gallery:s11"); return ok(tapID("gallery-s11-state-stale", wait: 4), "no stale entry") }
        screen("S11-chat-pending") { openTestRoute("gallery:s11"); return ok(tapID("gallery-s11-chat-pending", wait: 4), "no chat entry") }
        screen("S11-market-failed") { openTestRoute("gallery:s11"); return ok(tapID("gallery-s11-state-failed", wait: 4), "no failed entry") }
        screen("S11-save-conflict") { openTestRoute("gallery:s11"); return ok(tapID("gallery-s11-conflict", wait: 4), "no conflict entry") }
        screen("S11-lease") { openTestRoute("gallery:s11"); return ok(tapID("gallery-s11-lease", wait: 4), "no lease entry") }
        screen("S11-auctions-offline") {
            openTestRoute("gallery:s11")
            _ = tapID("gallery-s11-link-offline", wait: 4)
            openTestRoute("app:auctions")
            return nil
        }
        screen("S11-home-offline") {
            openTestRoute("gallery:s11")
            _ = tapID("gallery-s11-link-offline", wait: 4)
            fromHome()
            return nil
        }
    }
}
