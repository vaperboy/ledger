import XCTest

extension FeatureToursTests {

    private func openSection(_ name: String, marker: String) -> Bool {
        guard openPhoneApp("Marketplace") else { return false }
        if has(marker, wait: 3) { return true }
        _ = tapID("phone-tab-" + name, wait: 3)
        return has(marker, wait: 4)
    }

    func testT33_PlayerMarket() {
        step("market: Marketplace opens on Browse with search and a filter button") {
            guard openSection("Browse", marker: "mk-search") else { return .fail("no Browse page in the Marketplace: \(signature().text)") }
            for control in ["mk-search", "mk-filter"] {
                guard has(control, wait: 2) else { return .fail("no \(control): \(signature().text)") }
            }
            snap("market-browse")
            return health("marketplace browse")
        }
        step("market: the Materials filter lists every material with its price") {
            guard openSection("Browse", marker: "mk-search"), tapID("mk-filter", wait: 3), tapID("mk-chip-Materials", wait: 3, search: true), tapID("mk-filter-show", wait: 3, search: true) else { return .fail("no Materials filter: \(signature().text)") }
            guard find(wait: 5, { (h: Hit) -> Bool in h.id.hasPrefix("material-row-") }) != nil else { return .fail("no material rows: \(signature().text)") }
            snap("market-materials")
            return health("materials list")
        }
        step("market: a material opens with its price, its sellers and the import") {
            guard tapPrefix("material-row-", wait: 3), has("material-price", wait: 5) else { return .fail("no material page: \(signature().text)") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "material-buy" }, wait: 3, search: true) != nil else { return .fail("no Buy button: \(signature().text)") }
            snap("market-material")
            return health("material page")
        }
        step("market: the material leads to its production plan") {
            guard tapID("material-plan", wait: 3, search: true) else { return .skip("this material is not made by a recipe") }
            guard has("plan-profit", wait: 5) else { return .fail("no production plan: \(signature().text)") }
            snap("market-plan")
            let checked = health("production plan")
            _ = tapBack()
            _ = tapBack()
            return checked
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
