import XCTest

extension ScreenShotsTests {

    func testD_AppsMoneyAndMarket() {
        letter = "D"
        phoneApp("Bank", "app-bank")
        screen("app-bank-account") { inApp("the Bank did not open on the account") { has("bank-balance", wait: 3) } }
        lower("app-bank-lower", on: appOpen, why: "the Bank did not open")
        appPart("app-bank-statements", "bank-tab-Statements", strip: "bank-tab-")
        phoneApp("Profile", "app-stats")
        appPart("app-stats-tab", "profile-tab-Records", strip: "profile-tab-")
        page("app-stats-statements") { inApp("no stats-statements row") { tapMid("stats-statements") || seekText("Bank statements") } }
        phoneApp("Insurance", "app-insurance")
        phoneApp("Invest", "app-market")
        for part in ["Invest", "Exchange"] {
            appPart("app-market-" + part.lowercased(), "market-tab-" + part, strip: "market-tab-")
        }
        phoneApp("Luxury", "app-luxury")
        screen("app-luxury-showroom", settle: 1.5) {
            inApp("no showroom") { buttonUp(prefix: "luxury-tab-", wait: 4) }
        }
        appPart("app-luxury-vault", "luxury-tab-vault", strip: "luxury-tab-")
    }

    func testE_AppsShopsAndWorld() {
        letter = "E"
        phoneApp("Marketplace", "app-marketplace")
        phoneApp("Marketplace", "app-auctions", tab: "Auctions")
        phoneApp("AirStay", "app-airstay")
        screen("app-reviews") {
            let why: String? = openApp("Rankings")
            appOpen = why == nil
            if why == nil, !(tapID("rank-more", wait: 3) && tapID("phone-tab-Reviews", wait: 3)) { return "no Customer reviews row under More" }
            return why
        }
        phoneApp("Rankings", "app-rankings")
        screen("app-rankings-second-board") {
            inApp("no board-kind selector") {
                tapID("rank-choose-list", wait: 3) && tapID("board-kind-tradingResult", wait: 3) && tapID("rank-show", wait: 3)
            }
        }
    }

    func testF_AppsDailyAndYou() {
        letter = "F"
        phoneApp("Inbox", "app-inbox")
        page("app-inbox-message") { inApp("no message row in the Inbox") { _ = tapID("inbox-filter-All", wait: 3); return seekID("inbox-row") } }
        phoneApp("Inbox", "app-news", tab: "News")
        for part in ["players", "weather"] {
            appPart("app-news-" + part, "news-section-" + part, strip: "news-section-")
        }
        phoneApp("Settings", "app-settings")
        lower("app-settings-lower", on: appOpen, why: "Settings did not open")
        phoneApp("Profile", "app-profile")
        lower("app-profile-lower", on: appOpen, why: "the Profile did not open")
        page("app-profile-trophies") { inApp("no profile-trophies-all link") { seekID("profile-trophies-all") } }
    }

    private func playOneDay() {
        guard goTab("Home"), tapID("next-day", wait: 4) else { return }
        let first: [String] = ["report-continue", "daily-continue", "alarm-choice-0", "moment-continue", "alert-continue"]
        var n = 0
        while n < 8 && popupUp(n == 0 ? 6 : 2) {
            closePopup(prefer: first)
            n += 1
        }
    }

    func testG_Store() {
        letter = "G"
        act { playOneDay() }
        screen("store-1-top") {
            appOpen = goTab("Store")
            return ok(appOpen, "no Store tab")
        }
        for door in ["cards", "looks", "offers", "boxes", "gold", "plans"] {
            screen("store-shelf-" + door) {
                guard storeTop() else { return "no Store tab" }
                return ok(tapID(door == "gold" ? "gold-pill-store" : "store-door-" + door, wait: 3, search: door != "gold"), "no way to " + door)
            }
        }
        act { _ = storeTop() }
        scrolled("store", on: appOpen, why: "the Store did not open", pages: 3)
        screen("store-odds") {
            guard storeTop(), tapID("store-door-boxes", wait: 3) else { return "no Boxes door" }
            guard tapMid("store-box-elite") else { return "no box row" }
            return ok(tapMid("box-info") && has("chances-table", wait: 4), "no chances page")
        }
        screen("store-look-page") {
            guard storeTop(), tapID("store-door-looks", wait: 3, search: true) else { return "no Looks door" }
            guard seek(drags: 14, { (h: Hit) -> Bool in h.type == .button && h.enabled && h.id.hasPrefix("skin-") }) else { return "no look to open" }
            return ok(has("look-more", wait: 4), "no item page")
        }
        popup("store-plan-options") {
            guard storeTop(), tapID("store-door-plans", wait: 3, search: true) else { return "no Plans door" }
            return ok(tapMid("plan-plus"), "no Plus plan tile")
        }
    }

    func testG2_SeasonAndBox() {
        letter = "G"
        shotNumber = 12
        act { playOneDay() }
        var season = false
        screen("app-goals") {
            appOpen = goTab("Home") && tapID("home-goals", wait: 3) && has("goals-app", wait: 3)
            _ = appOpen && tapID("goals-tab-Missions", wait: 3)
            return ok(appOpen, "the Goals button on Home did not open Goals")
        }
        screen("app-season") {
            season = has("goals-app", wait: 1) && tapID("goals-tab-Pass", wait: 2)
            return ok(season, "no Battle Pass tab on the Goals screen")
        }
        screen("season-collection") { when(season, off: "the Battle Pass did not open", "no Collection tab") { seekID("season-tab-Collection") } }
        screen("season-claimed", settle: 2) {
            guard season else { return "the Battle Pass did not open" }
            guard seekID("season-tab-Track") else { return "no Track tab" }
            return ok(seekLabelPrefix("Claim "), "no reward ready to claim in this game")
        }
        act { clearPopups() }
        var box = false
        screen("loot-box") {
            guard storeTop() else { return "the Store did not open" }
            guard seek(drags: 14, { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("store-box-") }) else { return "no box in stock and no paid boxes offered here" }
            box = has("box-open", wait: 4)
            return ok(box, "the box page did not open")
        }
        var outcome = "none"
        screen("loot-box-confirm") {
            guard box else { return "the box page did not open" }
            guard tapEnabled("box-open", wait: 2) else { return "Open is disabled: no box in stock, or paid boxes are not offered here" }
            pause(0.4)
            if onScreenText("Not enough gold") {
                outcome = "short"
                return "no confirmation is asked: not enough gold"
            }
            if has("box-skip", wait: 3) || has("box-done", wait: 1) {
                outcome = "opened"
                return "no confirmation is asked: Open opens the box at a tap"
            }
            return "nothing happened after Open"
        }
        screen("loot-box-opening", settle: 0.2) { ok(outcome == "opened", "no box was opened") }
        screen("loot-box-opened", settle: 6) { ok(outcome == "opened", "no box was opened") }
        screen("loot-box-not-enough-gold") { ok(outcome == "short", "not shown: gold was enough, or no box could be tried") }
        act { if outcome == "opened" { tapEnabled("box-done", wait: 4) } }
        act { clearPopups(4) }
        page("profile-shelf") {
            guard openApp("Profile") == nil else { return "the Profile app did not open" }
            return ok(seekID("profile-shelf", drags: 14), "no trophy shelf")
        }
    }

    func testH_PlayerCustomise() {
        letter = "H"
        var custom = false
        screen("customise-card") {
            guard openApp("Profile") == nil else { return "the Profile app did not open" }
            custom = seekID("profile-customise") && buttonUp(prefix: "wardrobe-tab-", wait: 4)
            return ok(custom, "no profile-customise button, or its page did not open")
        }
        for tab in ["Hair", "Face", "Outfit"] {
            screen("customise-" + tab.lowercased()) {
                when(custom, off: "My look did not open", "no wardrobe-tab-\(tab) segment") { tapInStrip("wardrobe-tab-" + tab, stripPrefix: "wardrobe-tab-") }
            }
        }
        screen("customise-more") {
            when(custom, off: "My look did not open", "no Name, card and more row") { seekID("wardrobe-more") }
        }
    }
}
