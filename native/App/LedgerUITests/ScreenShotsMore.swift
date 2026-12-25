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
        screen("app-world") {
            openFromHome("world:overview")
            appOpen = has("world-app", wait: 6)
            return ok(appOpen, "the World panel did not open")
        }
        for part in ["Countries", "People"] {
            screen("app-world-" + part.lowercased()) {
                inApp("no world-tab-\(part) button") {
                    tapWhere(wait: 3) { (h: Hit) -> Bool in h.id == "world-tab-" + part } || tapLabel(part, wait: 1)
                }
            }
        }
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
            guard tapID("game-over-start", wait: 8) else { return "no Start over button" }
            return ok(!has("game-over-start", wait: 12), "the game over screen stayed after Start over")
        }
    }

    func testL_GalleryAndPlans() {
        letter = "L"
        screen("gallery") {
            openFromHome("gallery")
            return ok(has("gallery-screen", wait: 6), "the gallery did not open")
        }
        screen("gallery-popups") {
            openFromHome("gallery:popups")
            return ok(has("gallery-screen", wait: 6), "no Popups section")
        }
        screen("plans") {
            openTestRoute("plans")
            return ok(has("store-pass-row", wait: 6), "Plans and pass did not open")
        }
    }

    func testS9_RewardsAndStore() {
        letter = "S"
        screen("S9-store-top") { fromHome(); openTestRoute("store"); return ok(has("tab-Store", wait: 4), "the Store tab did not show") }
        screen("S9-shelf") { openTestRoute("shelf"); return nil }
        screen("S9-wardrobe") { openTestRoute("customise"); return nil }
        screen("S9-season") { openTestRoute("seasonPass"); return nil }
    }

    func testS11_Online() {
        letter = "S"
        func entry(_ id: String) -> Bool {
            openFromHome("gallery:s11")
            return seekID(id, drags: 14)
        }
        screen("S11-friends-stale") { ok(entry("gallery-s11-state-stale"), "no stale entry") }
        screen("S11-chat-pending") { ok(entry("gallery-s11-chat-pending"), "no chat entry") }
        screen("S11-market-failed") { ok(entry("gallery-s11-state-failed"), "no failed entry") }
        screen("S11-save-conflict") { ok(entry("gallery-s11-conflict"), "no conflict entry") }
        screen("S11-lease") { ok(entry("gallery-s11-lease"), "no lease entry") }
        screen("S11-auctions-offline") {
            _ = entry("gallery-s11-link-offline")
            openTestRoute("app:auctions")
            return nil
        }
        screen("S11-home-offline") {
            _ = entry("gallery-s11-link-offline")
            fromHome()
            return nil
        }
    }
}
