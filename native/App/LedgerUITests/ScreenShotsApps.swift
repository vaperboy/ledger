import XCTest

extension ScreenShotsTests {

    func testD_AppsMoneyAndMarket() {
        letter = "D"
        phoneApp("Bank", "app-bank")
        screen("app-bank-account") { inApp("no bank-pick-personal row") { tapID("bank-pick-personal", wait: 3) } }
        lower("app-bank-lower", on: appOpen, why: "the Bank did not open")
        appPart("app-bank-statements", "bank-tab-Statements", strip: "bank-tab-")
        phoneApp("Profile", "app-stats")
        appPart("app-stats-tab", "profile-tab-Records", strip: "profile-tab-")
        page("app-stats-reports") { inApp("no stats-reports row") { tapMid("stats-reports") || seekText("Reports") } }
        screen("S4-report-movements") { inApp("no stats-reports row or Transactions row") { tapMid("stats-reports") && tapText("Transactions", wait: 3) } }
        act { _ = tapBack(); pause(0.4) }
        screen("S4-report-bills") { inApp("no Bills and payroll row") { tapText("Bills and payroll", wait: 3) } }
        act { _ = tapBack(); pause(0.4); _ = tapBack(); pause(0.4) }
        page("app-stats-money") { inApp("no stats-money row") { tapMid("stats-money") || seekText("Where the money went") } }
        page("app-stats-annual") { inApp("no stats-annual row: no finished year in this game") { tapMid("stats-annual", drags: 6) } }
        phoneApp("Insurance", "app-insurance")
        phoneApp("Invest", "app-market")
        for part in ["Invest", "Exchange"] {
            appPart("app-market-" + part.lowercased(), "market-tab-" + part, strip: "market-tab-")
        }
        phoneApp("Luxury", "app-luxury")
        screen("app-luxury-showroom", settle: 1.5) {
            inApp("no luxury-apply button and no showroom") {
                if buttonUp(prefix: "luxury-tab-", wait: 1) { return true }
                return tapID("luxury-apply", wait: 3) && buttonUp(prefix: "luxury-tab-", wait: 4)
            }
        }
        appPart("app-luxury-vault", "luxury-tab-vault", strip: "luxury-tab-")
    }

    func testE_AppsShopsAndWorld() {
        letter = "E"
        phoneApp("Marketplace", "app-marketplace")
        phoneApp("Marketplace", "app-auctions", tab: "Auctions")
        phoneApp("AirStay", "app-airstay")
        phoneApp("TechPro", "app-techpro")
        phoneApp("Rankings", "app-reviews", tab: "Reviews")
        phoneApp("Rankings", "app-rankings")
        screen("app-rankings-second-board") {
            inApp("no board-kind selector") {
                tapID("board-kind", wait: 3) && tapText("Trading result", wait: 2)
            }
        }
        screen("app-world") {
            openFromHome("world:overview")
            appOpen = has("world-app", wait: 6)
            return ok(appOpen, "the World panel did not open: it needs an administrator")
        }
        for part in ["Countries", "People"] {
            screen("app-world-" + part.lowercased()) {
                inApp("no world-tab-\(part) button") {
                    tapWhere(wait: 3) { (h: Hit) -> Bool in h.id == "world-tab-" + part } || tapLabel(part, wait: 1)
                }
            }
        }
    }

    func testF_AppsDailyAndYou() {
        letter = "F"
        phoneApp("Inbox", "app-inbox")
        page("app-inbox-message") { inApp("no message row in the Inbox") { seekID("inbox-row") } }
        phoneApp("Inbox", "app-news", tab: "News")
        for part in ["players", "government", "weather"] {
            appPart("app-news-" + part, "news-section-" + part, strip: "news-section-")
        }
        phoneApp("Notebook", "app-desk")
        phoneApp("Settings", "app-settings")
        lower("app-settings-lower", on: appOpen, why: "Settings did not open")
        page("app-settings-save-slots") { inApp("no Save slots row") { seekText("Save slots") } }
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

    func testG_StoreSeasonAndLootBox() {
        letter = "G"
        act { playOneDay() }
        screen("store-1-top") {
            appOpen = goTab("Store")
            return ok(appOpen, "no Store tab")
        }
        scrolled("store", on: appOpen, why: "the Store did not open", pages: 8)
        popup("store-redeem-code") {
            guard storeTop() else { return "no Store tab" }
            return ok(seekID("store-redeem", drags: 14), "no gift code row")
        }
        popup("store-odds") {
            guard storeTop() else { return "no Store tab" }
            return ok(tapMid("box-info"), "no odds button")
        }
        popup("store-buy-confirm") {
            guard storeTop() else { return "no Store tab" }
            return ok(seek(drags: 14) { (h: Hit) -> Bool in h.type == .button && h.enabled && h.id.hasPrefix("shelf-") }, "no shelf item left to buy")
        }
        popup("store-plan-options") {
            guard storeTop() else { return "no Store tab" }
            return ok(tapMid("plan-plus"), "no Plus plan tile")
        }
        page("store-save-slots") {
            guard storeTop() else { return "no Store tab" }
            return ok(seekID("store-shelf", drags: 14), "no save slots link")
        }
        var season = false
        screen("app-goals") {
            _ = openApp("Goals")
            return ok(has("goals-app", wait: 2), "no Goals tile on the Phone grid")
        }
        for tab in ["Week", "Season", "Ladder"] {
            screen("goals-" + tab.lowercased()) { when(has("goals-app", wait: 1), off: "Goals did not open", "no \(tab) tab") { seekLabelPrefix(tab) } }
        }
        screen("app-season") {
            season = has("goals-app", wait: 1) && (tapID("goals-pass", wait: 1) || tapLabel("Season pass", wait: 2))
            return ok(season, "no season pass strip on the Goals screen")
        }
        for part in ["Collection"] {
            screen("season-" + part.lowercased()) { when(season, off: "the Season pass did not open", "no \(part) tab") { seekLabel(part) } }
        }
        screen("season-claimed", settle: 2) {
            guard season else { return "the Season pass did not open" }
            guard seekLabel("Rewards") else { return "no Rewards tab" }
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
            pause(1.5)
            if onScreenText("You opened") {
                outcome = "opened"
                return "no confirmation was asked: the box came from stock"
            }
            if onScreenText("Not enough gold") {
                outcome = "short"
                return "no confirmation was asked: not enough gold"
            }
            guard has("confirm-go", wait: 2) else { return "nothing happened after Open" }
            outcome = "confirm"
            return nil
        }
        act {
            guard outcome == "confirm" else { return }
            closePopup(prefer: ["confirm-go"])
            let result: Hit? = find(wait: 8, { (h: Hit) -> Bool in h.label.localizedCaseInsensitiveContains("You opened") })
            if result != nil { outcome = "opened" } else if onScreenText("Not enough gold") { outcome = "short" } else { outcome = "none" }
        }
        screen("loot-box-opening", settle: 0.2) { ok(outcome == "opened", "no box was opened") }
        screen("loot-box-opened", settle: 6) { ok(outcome == "opened", "no box was opened") }
        screen("loot-box-not-enough-gold") { ok(outcome == "short", "not shown: gold was enough, or no box could be tried") }
        act { clearPopups(4) }
        page("profile-collection") {
            guard openApp("Profile") == nil else { return "the Profile app did not open" }
            return ok(seekID("profile-collection", drags: 14), "no collection link")
        }
    }

    func testH_PlayerCustomise() {
        letter = "H"
        var custom = false
        screen("customise-card") {
            guard openApp("Profile") == nil else { return "the Profile app did not open" }
            custom = seekID("profile-customise") && buttonUp(prefix: "customise-part-", wait: 4)
            return ok(custom, "no profile-customise button, or its page did not open")
        }
        var character = false
        screen("customise-character") {
            guard custom else { return "the customise page did not open" }
            character = tapInStrip("customise-part-character", stripPrefix: "customise-part-") && buttonUp(prefix: "customise-look-", wait: 3)
            return ok(character, "no customise-part-character tile, or it has no look tabs")
        }
        for look in ["hair", "outfit"] {
            screen("customise-character-" + look) {
                when(character, off: "the character part did not open", "no customise-look-\(look) segment") { tapInStrip("customise-look-" + look, stripPrefix: "customise-look-") }
            }
        }
        for part in ["backdrop", "flair"] {
            screen("customise-" + part) {
                when(custom, off: "the customise page did not open", "no customise-part-\(part) chip") { tapInStrip("customise-part-" + part, stripPrefix: "customise-part-") }
            }
        }
        page("profile-friends") {
            guard openApp("Profile") == nil else { return "the Profile app did not open" }
            return ok(seekID("profile-add-friend"), "no profile-add-friend link")
        }
    }
}
