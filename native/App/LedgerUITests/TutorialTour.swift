import XCTest

final class TutorialTour: LoopTourCase {
    private static let keep: [String] = ["-ui-keep-saves"]
    private static let interruptions: [String] = ["founding-continue", "moment-continue", "alarm-choice-0", "alert-continue", "report-continue", "day-event-skip"]
    private static let taps: [String: String] = [
        "Tap here to start your first business.": "home-start-business",
        "Now tap Choose.": "first-trade-open",
        "Now tap Choose this place.": "city-choose",
        "Give it a name, then tap Write the papers.": "new-company-start",
        "Now tap Pay and register!": "new-company-pay",
        "Tap here to set up your company.": "new-company-set-up",
        "First, tap Find a place.": "setup-place",
        "Now buy the equipment.": "setup-equipment",
        "Tap Choose what to sell.": "setup-sell",
        "Tap Order goods.": "setup-goods",
        "Order your first goods.": "setup-stock",
        "All ready. Tap Open the doors!": "setup-open",
        "Tap your prices.": "company-tab-sales",
        "Tap Manage at the top.": "company-tab-manage",
        "Tap Results to see your money.": "company-tab-results",
        "Tap Next day and see who buys.": "next-day",
        "Tell people about your shop. Tap Marketing.": "manage-marketing",
        "Read your wish, then tap Ask agencies for ideas.": "marketing-ask",
        "Read the deal, then tap this button.": "contract-continue",
        "Tap this button to sign the deal.": "contract-sign",
        "Tap Reviews to see who buys.": "phone-app-Reviews",
        "Tap Stock to see who sends your things.": "manage-suppliers",
        "Tap Stock: the things you have to sell.": "manage-stock",
        "Tap Team to hire a helper.": "company-tab-team",
        "Tap Team to see your people.": "company-tab-team",
        "Tap Bank to see your money.": "home-bank",
        "Tap Bank.": "phone-app-Bank",
        "Tap Pay tax.": "bank-tab-Tax",
        "Tap Insurance.": "phone-app-Insurance",
        "Tap Phone at the bottom.": "tab-Phone",
        "Tap Map at the bottom.": "tab-Map",
        "Tap Goals to see your prizes.": "home-goals",
        "Tap Home at the bottom.": "tab-Home",
        "Tap the X to close this.": "popup-close",
    ]
    private static let prefixTaps: [String: String] = ["Tap your business to open it.": "home-company-", "Tap what you sell to pick its price.": "sales-item-", "Turn on one thing to sell.": "offer-item-"]
    private static let goBack: String = "Go back. Tap the arrow at the top."
    private static let sign: String = "Sign your name here with your finger."
    private static let price: String = "Pick a price, then tap Use this price."
    private static let pickRow: String = "Tap what you sell to pick its price."
    private static let acknowledged: [String] = [
        "Customers are the people who buy from you.", "Suppliers send you the things you sell.", "Tap Talk to meet this person.",
        "Tap the kind of worker you need.", "Tap this button to find people.", "People answer in a few days.",
        "Tap Hire to find a helper.", "These are your people and what they earn.",
        "Money in and out. Profit: money you keep.", "Your Phone holds your apps, like a real one.", "This is your Bank. Your money lives here.",
        "Tax: money you pay the country. Pay here.", "Insurance pays you back when something bad happens.", "Goals give you prizes. Pick one to try.",
        "Here you rent or buy places in town.", "Now sell, earn and hire. Tap Next day.", "Nothing to tap here. Tap Later to go on.",
        "Go with this one, if you like it.", "People are hearing about your shop now.",
    ]
    private static let order: [String] = [
        "Tap your business to open it.", "Tap what you sell to pick its price.", "Tap Next day and see who buys.",
        "Read your wish, then tap Ask agencies for ideas.", "Customers are the people who buy from you.", "Money in and out. Profit: money you keep.", "This is your Bank. Your money lives here.",
        "Tax: money you pay the country. Pay here.", "Goals give you prizes. Pick one to try.", "Here you rent or buy places in town.",
        "Now sell, earn and hire. Tap Next day.",
    ]

    private static let pickPlace: String = "Pick a place, then tap Take this place."
    private static let pickRole: String = "Tap the kind of worker you need."
    private static let findPeople: String = "Tap this button to find people."
    private static let meet: String = "Tap Talk to meet this person."

    private var heard: [String] = []

    override var launchFlags: [String] { Self.freshFlags + Self.keep + ["-ui-fresh-saves"] + (name.contains("AGuest") ? ["-ui-require-apple"] : []) }

    private func says() -> String {
        let b: XCUIElement = element("coach-bubble")
        return b.exists ? b.label : ""
    }

    private func expectGuide(_ words: String, _ name: String, within limit: TimeInterval = 20) {
        let found: Bool = waitFor(name, within: limit, report: false) { says() == words } != nil
        record(found, name, found ? words : "bubble reads '\(says())'")
        shot("tutorial-" + name)
    }

    private func first(prefix: String) -> XCUIElement { buttons(prefix: prefix).firstMatch }

    private func checkRoom(_ words: String, _ target: XCUIElement) {
        let tip: XCUIElement = element("coach-bubble")
        guard tip.exists, target.exists else { return }
        let parts: [CGRect] = [tip.staticTexts[words], app.buttons["coach-skip"], app.buttons["coach-next"]].filter { $0.exists }.map { $0.frame }
        guard let first = parts.first else { return record(false, "'\(words)' has words on screen", "none") }
        let box: CGRect = parts.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -16, dy: -8)
        let covered: CGRect = box.intersection(target.frame)
        let hidden: Bool = !covered.isNull && covered.width > 2 && covered.height > 2
        record(!hidden, "'\(words)' does not cover its target", "tip \(box), target \(target.frame)")
        record(app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1).contains(box), "'\(words)' fits on screen", "tip \(box)")
    }

    private func clearInterruptions() -> Bool {
        for id in Self.interruptions where app.buttons[id].exists && app.buttons[id].isHittable {
            app.buttons[id].tap()
            return true
        }
        return false
    }

    private func obey(_ words: String) -> Bool {
        if words == "Tap the business you want to run." { return chooseFirstTrade() }
        if words == Self.price || words == Self.pickRow, element("item-price-done").exists {
            element("item-price-done").tap()
            return true
        }
        if words == "Tap a free place on the map." {
            let row: XCUIElement = first(prefix: "city-row-free-")
            if !row.exists { app.buttons["city-list"].firstMatch.tap() }
            guard row.waitForExistence(timeout: 8) else { return false }
            row.tap()
            return true
        }
        if words == Self.sign {
            app.signFounding()
            return true
        }
        if words == Self.goBack {
            let close: XCUIElement = app.buttons["popup-close"].firstMatch
            let back: XCUIElement = close.exists && close.isHittable ? close : app.buttons["back-button"].firstMatch
            guard back.waitForExistence(timeout: 6) else { return false }
            back.tap()
            return true
        }
        if words == "Scroll down." || words == "Scroll down to find it." { app.swipeUp(velocity: .slow); return true }
        if words == "Scroll up." { app.swipeDown(velocity: .slow); return true }
        if Self.acknowledged.contains(words) {
            let next: XCUIElement = app.buttons["coach-next"]
            guard next.waitForExistence(timeout: 4) else { return false }
            next.tap()
            return true
        }
        if Self.taps[words] == "new-company-review" { app.leaveFoundingMap() }
        let target: XCUIElement
        if let id = Self.taps[words] { target = app.buttons[id].firstMatch } else if let prefix = Self.prefixTaps[words] { target = first(prefix: prefix) } else { return false }
        guard target.waitForExistence(timeout: 6) else { return false }
        checkRoom(words, target)
        target.tap()
        return true
    }

    private func follow(stopAt: Set<String> = [], detour: (String) -> Void = { _ in }) {
        let deadline: Date = Date().addingTimeInterval(1500)
        var quiet: Date = Date()
        var finished: Bool = false
        while Date() < deadline && !finished {
            if element("item-price-done").exists { element("item-price-done").tap(); quiet = Date(); continue }
            if clearInterruptions() { quiet = Date(); continue }
            let words: String = says()
            if !words.isEmpty, heard.last != words {
                heard.append(words)
                note("guide says: \(words)")
                shot("tutorial-\(heard.count)")
            }
            if stopAt.contains(words) { return }
            detour(words)
            let now: String = says()
            if obey(now) {
                quiet = Date()
                finished = now == "Now sell, earn and hire. Tap Next day."
                Thread.sleep(forTimeInterval: 0.8)
            } else if seconds(since: quiet) > 45 {
                record(false, "the guide never leaves the player stuck", "bubble reads '\(now)' after \(text(45))")
                return
            }
        }
        record(finished, "the whole tutorial can be finished by doing what it says", heard.joined(separator: " | "))
        let gone: Bool = waitFor("the guide leaves", within: 15, report: false) { !element("coach-skip").exists } != nil
        record(gone, "after the last step the guide leaves", says())
        var at: Int = 0
        for line in heard where at < Self.order.count && line == Self.order[at] { at += 1 }
        record(at == Self.order.count, "the story comes in order", at == Self.order.count ? "all told" : "missing '\(Self.order[at])'")
    }

    func testTheWholeTutorialByDoingWhatItSays() {
        chooseFounderProfile()
        follow()
    }

    func testAGuestPlaysTheTutorialAndTheCityAsksForAnAccount() {
        chooseFounderProfile()
        record(!element("apple-start-gate").exists, "a guest is not stopped before the first game", "no sign-in screen")
        follow()
        record(!element("account-page").exists, "the tutorial and the first company never ask for an account", heard.joined(separator: " | "))
        app.open(URL(string: "ledger://test/open?route=cityOffer")!)
        let buy: XCUIElement = app.buttons["city-buy"]
        guard buy.waitForExistence(timeout: LoopBudget.screen) else { return record(false, "a free place on the map has a price", "no buy button") }
        var tries: Int = 0
        while !buy.isHittable && tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
        buy.tap()
        record(element("account-page").waitForExistence(timeout: 10), "buying on the map asks for an account on a full page", "account-page")
        record(app.buttons["sign-in-apple"].waitForExistence(timeout: 10), "the page has Sign in with Apple", "sign-in-apple")
        shot("guest-account-page")
        record(element("account-page-kept").exists, "the page says the progress is kept", element("account-page-kept").label)
        let later: XCUIElement = app.buttons["account-page-later"]
        if !later.isHittable { app.swipeUp(velocity: .slow) }
        later.tap()
        let back: Bool = waitFor("the page closes", within: 8, report: false) { !element("account-page").exists } != nil
        record(back && buy.exists, "Not now returns to the place and nothing is bought", "city-buy still there")
    }

    func testTheWholeTutorialWithWrongTurns() {
        for id in ["start-new", "terms-accept"] where app.buttons[id].waitForExistence(timeout: 20) { app.buttons[id].tap() }
        let returning: Bool = !app.buttons["avatar-continue"].waitForExistence(timeout: 6)
        expectGuide(returning ? "Tap your country, then tap Start." : "Pick how you look, then tap Next.", "idle on the first screen", within: 25)
        for id in Self.founderSteps.dropFirst(2) {
            let button: XCUIElement = app.buttons[id].firstMatch
            if button.waitForExistence(timeout: LoopBudget.screen) { button.tap() }
        }
        var done: Set<String> = []
        follow { (words: String) in
            if words == Self.pickRow, done.insert("idle").inserted { idleOnTheTarget() }
            if words == Self.goBack, done.insert("menu").inserted { openAMenu() }
            if words == "Tap Next day and see who buys.", done.insert("page").inserted {
                goElsewhere()
                goToAnotherTab()
            }
            if words == "Customers are the people who buy from you.", done.insert("relaunch").inserted { quitAndComeBack(words) }
        }
        for turn in ["idle", "menu", "page", "relaunch"] { record(done.contains(turn), "the \(turn) detour was taken", done.sorted().joined(separator: ", ")) }
    }

    func testTheTutorialByBuyingThePlace() {
        chooseFounderProfile()
        var bought: Bool = false
        follow(stopAt: ["Tap your business to open it.", Self.pickRow]) { (words: String) in
            guard words == Self.pickPlace, !bought else { return }
            let buy: XCUIElement = app.buttons["Buy"].firstMatch
            var tries: Int = 0
            while !(buy.exists && buy.isHittable) && tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
            guard buy.exists && buy.isHittable else { return }
            buy.tap()
            bought = true
        }
        record(bought, "buy: the place can be bought at first start", heard.joined(separator: " | "))
        record(heard.contains("Now tap Choose this place."), "map: the first place is chosen on the city map", heard.joined(separator: " | "))
        record(heard.contains("Tap this button to sign the deal."), "buy: the guide walks the contract to the signature", heard.joined(separator: " | "))
        record(says() == "Tap your business to open it." || says() == Self.pickRow, "buy: the tutorial goes on after the deal", says())
        shot("tutorial-bought")
    }

    func testTheFirstPlaceIsChosenOnTheMap() {
        chooseFounderProfile()
        follow(stopAt: ["Pick a place, then tap Take this place."])
        record(heard.contains("Tap a free place on the map."), "map: founding opens the city map", heard.joined(separator: " | "))
        record(heard.contains("Now tap Choose this place."), "map: a place can be chosen", heard.joined(separator: " | "))
        record(element("premises-100").waitForExistence(timeout: 8), "map: the chosen place comes back to founding", says())
        record(app.buttons["founding-on-map"].exists, "map: the map is one tap away from the list", says())
        shot("founding-place-chosen")
    }

    func testTheHiringScreensOnPurpose() {
        chooseFounderProfile()
        let teamHire: String = "Tap Hire to find a helper."
        follow(stopAt: [teamHire, Self.pickRole, Self.findPeople, Self.meet])
        if says() == teamHire { app.buttons["team-hire-workers"].firstMatch.tap() }
        expectGuide(Self.pickRole, "hire-role")
        let role: XCUIElement = first(prefix: "hire-role-")
        guard role.waitForExistence(timeout: 8) else { return record(false, "hire: a kind of worker to tap", "none") }
        role.tap()
        expectGuide(Self.findPeople, "hire-find")
        let find: XCUIElement = app.buttons["hire-find-role"].firstMatch
        guard find.waitForExistence(timeout: 8) else { return record(false, "hire: the button to find people", "none") }
        find.tap()
        let agency: XCUIElement = app.buttons["hire-engage-agency"].firstMatch
        var tries: Int = 0
        while !(agency.exists && agency.isHittable) && tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
        guard agency.exists else { return record(false, "hire: the agency row", "none") }
        agency.tap()
        let pay: XCUIElement = app.buttons["confirm-go"].firstMatch
        guard pay.waitForExistence(timeout: 8) else { return record(false, "hire: the agency asks before it charges", "no confirm box") }
        record(says() != Self.findPeople, "hire: the guide waits while the box is open", says())
        pay.tap()
        for _ in 0..<6 where says() != Self.meet { app.swipeDown(velocity: .slow) }
        expectGuide(Self.meet, "hire-meet")
        let talk: XCUIElement = app.buttons["hire-talk-terms"].firstMatch
        guard talk.waitForExistence(timeout: 8) else { return record(false, "hire: a person to talk to", "none") }
        talk.tap()
        expectGuide("Tap an offer they will like.", "hire-talk", within: 20)
    }

    private func idleOnTheTarget() {
        let ringed: Bool = waitFor("idle: a ring appears", within: 14, report: false) { (element("coach-bubble").value as? String) == "Highlighted" } != nil
        record(ringed, "waiting brings a ring", "value \(String(describing: element("coach-bubble").value))")
        Thread.sleep(forTimeInterval: 10)
        shot("tutorial-idle-arrow")
    }

    private func openAMenu() {
        let row: XCUIElement = first(prefix: "sales-item-")
        guard row.waitForExistence(timeout: 6) else { record(false, "menu: a product row to open", "none"); return }
        row.tap()
        guard element("item-price-parts").waitForExistence(timeout: 8) else { record(false, "menu: the sheet opened", "no price sheet"); return }
        record(says() != "Tap Next day and see who buys.", "menu: the next step waits", says())
        shot("tutorial-menu-open")
        expectGuide(Self.goBack, "menu: the way out is shown", within: 12)
        let close: XCUIElement = app.buttons["popup-close"].firstMatch
        (close.exists ? close : app.buttons["back-button"].firstMatch).tap()
    }

    private func goElsewhere() {
        let goals: XCUIElement = app.buttons["home-goals"]
        guard goals.waitForExistence(timeout: 6) else { record(false, "page: Goals to open", "none"); return }
        goals.tap()
        expectGuide(Self.goBack, "page: the way back is shown", within: 12)
        app.buttons["back-button"].firstMatch.tap()
    }

    private func goToAnotherTab() {
        let others: [XCUIElement] = buttons(prefix: "tab-").allElementsBoundByIndex.filter { (b: XCUIElement) -> Bool in b.identifier != "tab-Home" && b.isHittable }
        for tab in others {
            tab.tap()
            if app.buttons["tab-Home"].waitForExistence(timeout: 3) {
                expectGuide("Tap Home at the bottom.", "tab: the way home is shown", within: 12)
                app.buttons["tab-Home"].tap()
                return
            }
        }
        note("tab: no other tab is open at this level")
    }

    private func quitAndComeBack(_ words: String) {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.terminate()
        app.launchArguments = Self.freshFlags + Self.keep
        app.launch()
        let resume: XCUIElement = app.buttons["start-continue"]
        if resume.waitForExistence(timeout: 20) { resume.tap() }
        let back: Bool = waitFor("relaunch: the guide is back", within: LoopBudget.founding, report: false) { !says().isEmpty } != nil
        record(back, "relaunch: the tutorial goes on where it was", "before '\(words)', after '\(says())'")
        shot("tutorial-relaunched")
    }
}
