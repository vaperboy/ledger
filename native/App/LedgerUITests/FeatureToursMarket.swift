import XCTest

extension FeatureToursTests {

    private func openSection(_ name: String, marker: String) -> Bool {
        guard openPhoneApp("Marketplace") else { return false }
        if has(marker, wait: 3) { return true }
        _ = tapID("phone-tab-" + name, wait: 3)
        return has(marker, wait: 4)
    }

    func testT33_PlayerMarket() {
        step("market: Marketplace opens on Browse with search and category chips") {
            guard openSection("Browse", marker: "mk-search") else { return .fail("no Browse page in the Marketplace: \(signature().text)") }
            for control in ["mk-search", "mk-chip-All"] {
                guard has(control, wait: 2) else { return .fail("no \(control): \(signature().text)") }
            }
            snap("market-browse")
            return health("marketplace browse")
        }
        step("market: a machine of yours can be listed inside the price band") {
            guard openSection("Sell", marker: "mk-sell") else { return .skip("no Sell page: \(signature().text)") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("trade-machine-sell-") }) != nil else { return .skip("no machine of yours in this game") }
            snap("market-machines")
            guard tapPrefix("trade-machine-sell-", wait: 3), has("trade-list", wait: 4) else { return .fail("no listing editor: \(signature().text)") }
            guard has("trade-price", wait: 2) else { return .fail("no price control") }
            snap("market-editor")
            guard tapEnabled("trade-list", wait: 3) else { closePopup(); return .fail("List is not tappable") }
            guard has("trade-new-listing", wait: 5) || has("mk-my-listings", wait: 5) else { return .fail("listing did not land on My listings: \(signature().text)") }
            return .pass()
        }
        step("market: My listings opens a listing with Renew and Withdraw") {
            guard openSection("My listings", marker: "mk-my-listings") else { return .skip("no My listings page: \(signature().text)") }
            guard tapPrefix("mk-mine-", wait: 5) else { return .skip("nothing listed in this run") }
            guard has("mk-renew", wait: 3), has("mk-withdraw", wait: 1) else { return .fail("no Renew or Withdraw") }
            snap("market-mine")
            return health("my listing")
        }
    }
}
