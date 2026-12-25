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
        step("store front: the top shows the box button and the way to all boxes") {
            guard openStoreTop() else { return .fail("the Store front page shows nothing: \(signature().text)") }
            guard find(wait: 3, { (h: Hit) -> Bool in h.id == "store-hero-open" || h.id == "store-open-all" || h.id == "store-open-pass" }) != nil else { return .fail("no main button on top: \(signature().text)") }
            snap("store-front-top")
            return health("store front top")
        }
        step("store front: Today only opens Offers with season picks and daily deals") {
            guard openStoreTop(), tapID("store-door-offers", wait: 4, search: true) else { return .skip("Offers not reachable") }
            dragPage(-420)
            snap("store-front-scrolled-1")
            dragPage(-420)
            snap("store-front-scrolled-2")
            guard find(wait: 2, { (h: Hit) -> Bool in h.id == "store-deals" || h.id.hasPrefix("store-deal-") || h.id.hasPrefix("store-season-") }) != nil else { return .fail("no deals or season picks while scrolling: \(signature().text)") }
            return health("store front scrolled", title: false)
        }
        step("store: the event scene opens the event page and the pass is on the Plans page") {
            guard openStoreTop() else { return .skip("Store not reachable") }
            if tapID("store-hero-event", wait: 4) {
                guard has("box-open", wait: 4) else { return .fail("the event scene opened no event page: \(signature().text)") }
                snap("store-event-page")
                guard tapBack() else { return .fail("no Back on the event page") }
            }
            guard openStoreTop(), tapID("store-door-plans", wait: 4, search: true) else { return .fail("no Plans door") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "store-open-pass" }, wait: 3, search: true) != nil else { return .fail("no pass rewards row: \(signature().text)") }
            snap("store-pass-row")
            return has("store-pass-row", wait: 2) ? .pass() : .fail("no Season Pass price row")
        }
        step("store front: a daily deal opens its page with its real price") {
            guard openStoreTop(), tapID("store-door-offers", wait: 4, search: true) else { return .skip("Offers not reachable") }
            guard tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("store-deal-") && h.type == .button }) else { return .skip("no deal card today") }
            guard has("look-buy", wait: 4) || has("look-short", wait: 1) else { return .fail("the deal opened no page with its price: \(signature().text)") }
            snap("store-deal-page")
            guard tapBack() else { return .fail("no Back on the deal page") }
            return has("store-deals", wait: 4) ? .pass() : .fail("Back did not return to Offers")
        }
        step("store front: a bundle asks before it buys") {
            guard openStoreTop(), tapID("store-door-offers", wait: 4, search: true) else { return .skip("Offers not reachable") }
            guard tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in (h.id.hasPrefix("store-set-") || h.id == "store-starter") && h.type == .button }) else { return .skip("no bundle on the front page") }
            guard has("store-offer-buy", wait: 3) else { return .fail("the bundle opened no page with its price: \(signature().text)") }
            snap("store-bundle-confirm")
            guard tapID("popup-close", wait: 2) else { return .fail("no Back on the bundle page") }
            return waitPopupGone(4) ? .pass() : .fail("Back did not close the bundle page")
        }
        step("store front: the deal of the day is bought on its page and is then yours") {
            guard openStoreTop(), tapID("store-door-offers", wait: 4, search: true), tapWhere(wait: 3, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("store-deal-") && h.type == .button }) else { return .skip("no deal to buy today") }
            guard tapID("look-buy", wait: 4) else { return .skip("not enough gold for the deal") }
            if popupUp(2) { _ = tapID("confirm-go", wait: 2); _ = waitPopupGone(4) }
            pause(2)
            snap("store-deal-bought")
            return has("look-buy") ? .fail("the deal can still be bought: \(signature().text)") : .pass()
        }
        step("store front: Home shows one small offer card for today's deal") {
            guard goTab("Home") else { return .skip("no Home tab") }
            guard has("home-offer-card", wait: 5) else { return .skip("no deal left to offer on Home") }
            snap("home-offer-card")
            return health("home offer", title: false)
        }
    }
}
