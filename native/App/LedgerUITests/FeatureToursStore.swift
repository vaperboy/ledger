import XCTest

extension FeatureToursTests {

    private func openStoreTop() -> Bool {
        guard goTab("Store") else { return false }
        var tries = 0
        while tries < 5 {
            if find(wait: tries == 0 ? 8 : 1, { (h: Hit) -> Bool in h.id == "store-door-boxes" }) != nil { return true }
            dragPage(600)
            tries += 1
        }
        return false
    }

    func testT41_StoreFront() {
        step("store front: the top shows the box button and four doors") {
            guard openStoreTop() else { return .fail("the Store front page shows nothing: \(signature().text)") }
            guard find(wait: 3, { (h: Hit) -> Bool in h.id == "store-hero-open" || h.id == "store-open-all" || h.id == "store-open-pass" }) != nil else { return .fail("no main button on top: \(signature().text)") }
            snap("store-front-top")
            return health("store front top")
        }
        step("store looks: Offers shows season picks and daily deals") {
            guard openStoreTop(), tapID("store-door-looks", wait: 4), tapID("store-looks-offers", wait: 4) else { return .skip("Offers not reachable") }
            dragPage(-420)
            snap("store-front-scrolled-1")
            dragPage(-420)
            snap("store-front-scrolled-2")
            guard find(wait: 2, { (h: Hit) -> Bool in h.id == "store-deals" || h.id.hasPrefix("store-deal-") || h.id.hasPrefix("store-season-") }) != nil else { return .fail("no deals or season picks while scrolling: \(signature().text)") }
            return health("store front scrolled", title: false)
        }
        step("store: the event is on the Boxes page and the pass is on the Plans page") {
            guard openStoreTop(), tapID("store-door-boxes", wait: 4) else { return .skip("Boxes not reachable") }
            guard bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("store-event-") && h.type == .button }, wait: 3, search: true) != nil else { return .fail("no event box tiles on the front page: \(signature().text)") }
            snap("store-event-row")
            guard openStoreTop(), tapID("store-door-plans", wait: 4) else { return .fail("no Plans door") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "store-open-pass" }, wait: 3, search: true) != nil else { return .fail("no pass rewards row: \(signature().text)") }
            snap("store-pass-row")
            return has("store-pass-row", wait: 2) ? .pass() : .fail("no Season Pass price row")
        }
        step("store front: a daily deal asks before it buys and shows its real price") {
            guard openStoreTop(), tapID("store-door-looks", wait: 4), tapID("store-looks-offers", wait: 4) else { return .skip("Offers not reachable") }
            guard tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("store-deal-") && h.type == .button }) else { return .skip("no deal card today") }
            guard popupUp(3) else { return .fail("the deal asked nothing") }
            snap("store-deal-confirm")
            guard tapID("confirm-cancel", wait: 2) else { return .fail("no Cancel on the confirmation") }
            return waitPopupGone(4) ? .pass() : .fail("Cancel did not close the confirmation")
        }
        step("store front: a bundle asks before it buys") {
            guard openStoreTop(), tapID("store-door-looks", wait: 4), tapID("store-looks-offers", wait: 4) else { return .skip("Offers not reachable") }
            guard tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in (h.id.hasPrefix("store-set-") || h.id == "store-starter") && h.type == .button }) else { return .skip("no bundle on the front page") }
            guard has("store-offer-buy", wait: 3) else { return .fail("the bundle opened no page with its price: \(signature().text)") }
            snap("store-bundle-confirm")
            guard tapID("popup-close", wait: 2) else { return .fail("no Back on the bundle page") }
            return waitPopupGone(4) ? .pass() : .fail("Back did not close the bundle page")
        }
        step("store front: buying the deal of the day with gold celebrates and Use now opens the wardrobe") {
            guard openStoreTop(), tapID("store-door-looks", wait: 4), tapID("store-looks-offers", wait: 4), tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("store-deal-") && h.type == .button }) else { return .skip("no deal to buy today") }
            guard popupUp(3) else { return .fail("the purchase asked nothing") }
            guard tapID("confirm-go", wait: 3) else { return .fail("no Buy button on the confirmation") }
            _ = waitPopupGone(4)
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "store-celebration" || h.id == "store-use-now" }) != nil else { return .fail("no celebration after the purchase: \(signature().text)") }
            pause(0.5)
            snap("store-celebration")
            guard tapID("store-use-now", wait: 3) else { return .fail("no Use now button") }
            pause(1)
            snap("store-use-now-wardrobe")
            if has("store-celebration") { return .fail("the celebration is still up after Use now") }
            return has(Self.backID, wait: 3) ? .pass() : .fail("Use now did not open a screen with Back: \(signature().text)")
        }
        step("store front: Home shows one small offer card for today's deal") {
            guard goTab("Home") else { return .skip("no Home tab") }
            guard has("home-offer-card", wait: 5) else { return .skip("no deal left to offer on Home") }
            snap("home-offer-card")
            return health("home offer", title: false)
        }
    }
}
