import XCTest

extension FeatureToursTests {

    private func openMapRoot() -> Bool {
        guard goTab("Map") else { return false }
        return openMapPanel()
    }

    func testT53_NavMapBack() {
        step("map: a place from the rent list is one Back away from the list") {
            guard openMapRoot(), tapID("build-rent-place", wait: 4, search: true) else { return .skip("no Rent a place button") }
            guard tapPrefix("rent-place-", wait: 6) else { return .skip("no place to rent") }
            guard has("stay-rent", wait: 8) else { return .fail("the listing did not open: " + signature().text) }
            guard tapBack() else { return .fail("no Back on the listing") }
            return find(wait: 5, { (h: Hit) -> Bool in h.id.hasPrefix("rent-place-") }) != nil ? .pass() : .fail("Back did not return to the rent list: " + signature().text)
        }
        step("map: after buying land Back does not show the contract again") {
            guard openMapRoot(), tapID("build-buy-plot", wait: 4, search: true) else { return .fail("Buy land did not open") }
            _ = tapID("plot-district-Outskirts", wait: 6, search: true)
            guard tapID("plot-continue", wait: 3, search: true), tapID("plot-read", wait: 6, search: true),
                  tapID("contract-pay-cash", wait: 6, search: true), tapID("contract-continue", wait: 3, search: true),
                  has("plot-more", wait: 8) else { return .skip("the plot could not be bought: " + signature().text) }
            guard tapBack() else { return .fail("no Back on the new plot") }
            pause(1)
            if has("plot-read", wait: 1) || has("contract-continue", wait: 1) || has("plot-continue", wait: 1) { return .fail("Back walked into the sale: " + signature().text) }
            return find(wait: 4, { (h: Hit) -> Bool in h.id == "build-buy-plot" || h.id == "build-overview-open" }) != nil ? .pass() : .fail("Back did not land on the map: " + signature().text)
        }
        step("map: after starting a build Back returns to the plot, not the forms") {
            guard openMapRoot(), tapID("build-buy-plot", wait: 4, search: true) else { return .fail("Buy land did not open") }
            _ = tapID("plot-district-Outskirts", wait: 6, search: true)
            guard tapID("plot-continue", wait: 3, search: true), tapID("plot-read", wait: 6, search: true),
                  tapID("contract-pay-cash", wait: 6, search: true), tapID("contract-continue", wait: 3, search: true),
                  tapID("plot-build", wait: 8, search: true), tapID("build-continue", wait: 6, search: true),
                  tapID("contract-runner-myself", wait: 6, search: true), has("project-status", wait: 8) else { return .skip("no build could be started: " + signature().text) }
            guard tapBack() else { return .fail("no Back on the project") }
            pause(1)
            if has("contract-runner-myself", wait: 1) || has("build-continue", wait: 1) { return .fail("Back walked into the used forms: " + signature().text) }
            return .pass()
        }
        step("my home: a design list is one Back away from My home") {
            guard openMapRoot(), tapID("build-my-home", wait: 4, search: true) else { return .skip("no My home button") }
            guard tapID("homes-build", wait: 6, search: true) else { return .skip("no Build a home button") }
            guard find(wait: 5, { (h: Hit) -> Bool in h.id.hasPrefix("home-design-") }) != nil else { return .fail("the designs did not open: " + signature().text) }
            guard tapBack() else { return .fail("no Back on the designs") }
            return has("homes-build", wait: 5) ? .pass() : .fail("Back did not return to My home: " + signature().text)
        }
        step("the store map picker offers no door behind itself and closes") {
            app.open(URL(string: "ledger://test/open?route=entity:trade:cafe")!)
            guard tapID("location-add", wait: 10, search: true), tapID("store-on-map", wait: 8, search: true) else { return .skip("no store map in this game") }
            guard tapID("city-list", wait: 8), tapPrefix("city-row-free-", wait: 6) else { return .fail("no free place in the picker: " + signature().text) }
            guard bringIn({ (h: Hit) -> Bool in h.id == "city-choose" }, wait: 6, search: true) != nil else { return .fail("no Choose this place: " + signature().text) }
            if has("city-residents", wait: 1) || has("city-filter", wait: 1) { return .fail("the picker still offers a page hidden behind it") }
            guard tapWhere(wait: 3, { (h: Hit) -> Bool in h.label == "Close" && h.type == .button && h.id.isEmpty }) else { return .fail("no Close on the picker") }
            return has("store-on-map", wait: 5) ? .pass() : .fail("Close did not return to the store flow: " + signature().text)
        }
    }
}
