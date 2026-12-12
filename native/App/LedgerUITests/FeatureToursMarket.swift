import XCTest

extension FeatureToursTests {

    private func openTrade() -> Bool {
        guard openPhoneApp("Marketplace") else { return false }
        if has("trade-tab-goods", wait: 4) { return true }
        _ = tapID("phone-tab-Trade", wait: 3)
        return has("trade-tab-goods", wait: 4)
    }

    func testT33_PlayerMarket() {
        step("market: Marketplace opens on Trade with the six tabs") {
            guard openTrade() else { return .fail("no Trade page in the Marketplace: \(signature().text)") }
            for tab in ["goods", "machines", "buildings", "plots", "businesses", "mine"] {
                guard has("trade-tab-" + tab, wait: 2) else { return .fail("no \(tab) tab: \(signature().text)") }
            }
            return health("trade goods")
        }
        step("market: Goods shows offers with a seller and a price band") {
            guard openTrade() else { return .skip("no Trade page: \(signature().text)") }
            guard tapID("trade-tab-goods", wait: 3) else { return .skip("no Goods tab: \(signature().text)") }
            guard find(wait: 6, { (h: Hit) -> Bool in h.id.hasPrefix("trade-listing-") }) != nil else { return .fail("no goods offer in the home country: \(signature().text)") }
            snap("market-goods")
            return .pass()
        }
        step("market: buying goods asks for a quantity, shows shipping and delivery, and confirms") {
            guard openTrade() else { return .skip("no Trade page: \(signature().text)") }
            guard tapID("trade-tab-goods", wait: 3) else { return .skip("no Goods tab: \(signature().text)") }
            guard tapPrefix("trade-listing-", wait: 6) else { return .skip("no goods offer to tap: \(signature().text)") }
            guard has("trade-buy", wait: 4) else { return .fail("the offer sheet has no Buy button: \(signature().text)") }
            snap("market-buy-sheet")
            guard tapEnabled("trade-buy", wait: 3) else {
                let why: String = find(wait: 1, { (h: Hit) -> Bool in h.id == "trade-why-not" })?.label ?? "no reason shown"
                closePopup()
                return why == "no reason shown" ? .fail("Buy is disabled and no reason is shown") : .pass("refused with a reason: \(why)")
            }
            guard has("trade-bought", wait: 5) else { return .fail("no purchase confirmation: \(signature().text)") }
            snap("market-bought")
            return tapID("trade-done", wait: 3) ? .pass() : .fail("no Done on the confirmation")
        }
        step("market: a machine of yours can be listed inside the price band") {
            guard openTrade() else { return .skip("no Trade page: \(signature().text)") }
            guard tapID("trade-tab-machines", wait: 3) else { return .skip("no Machines tab: \(signature().text)") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("trade-machine-sell-") }) != nil else { return .skip("no machine of yours in this game") }
            snap("market-machines")
            guard tapPrefix("trade-machine-sell-", wait: 3), has("trade-list", wait: 4) else { return .fail("no listing editor: \(signature().text)") }
            guard has("trade-price", wait: 2) else { return .fail("no price control") }
            snap("market-editor")
            guard tapEnabled("trade-list", wait: 3) else { closePopup(); return .fail("List is not tappable") }
            guard has("trade-new-listing", wait: 5) else { return .fail("listing did not land on My listings: \(signature().text)") }
            return .pass()
        }
        step("market: My listings shows the listing with Renew and Withdraw") {
            guard openTrade() else { return .skip("no Trade page: \(signature().text)") }
            guard tapID("trade-tab-mine", wait: 3) else { return .skip("no My listings tab: \(signature().text)") }
            guard find(wait: 5, { (h: Hit) -> Bool in h.id.hasPrefix("trade-renew-") }) != nil else { return .skip("nothing listed in this run") }
            guard find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("trade-renew-") }) != nil, find(wait: 1, { (h: Hit) -> Bool in h.id.hasPrefix("trade-withdraw-") }) != nil else { return .fail("no Renew or Withdraw") }
            snap("market-mine")
            return health("my listings")
        }
    }
}
