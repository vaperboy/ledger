import XCTest

extension FeatureToursTests {

    private func openBuildTab() -> Bool {
        guard goTab("Map") else { return false }
        return openMapPanel()
    }

    func openMapPanel() -> Bool {
        if has("build-buy-plot", wait: 1) { return true }
        if has("city-more-back", wait: 1) { _ = tapID("city-more-back") }
        _ = tapID("build-overview-open", wait: 6)
        return find(wait: 6, { (h: Hit) -> Bool in h.id == "build-buy-plot" }) != nil
    }

    private func openBuildList() -> Bool {
        guard openBuildTab() else { return false }
        if has("build-show-map", wait: 1) { return true }
        _ = tapID("city-more", wait: 3, search: true)
        return tapID("build-show-list", wait: 4) && has("build-show-map", wait: 4)
    }

    func testT25_Build() {
        step("build: the tab opens on the map and lists the property") {
            guard openBuildTab() else { return .fail("the Build tab did not open on its map: " + tabState()) }
            guard tapID("city-more", wait: 4, search: true), has("city-counts", wait: 4) else { return .fail("More shows no counts: " + signature().text) }
            guard tapID("city-more-back", wait: 3) else { return .fail("no way back from More: " + signature().text) }
            guard openBuildList() else { return .fail("the property list did not open: " + signature().text) }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-building-") }) != nil else { return .fail("no finished building in the list: " + signature().text) }
            return health("build tab")
        }
        step("build: the list button shows every property and the pin goes back to the map") {
            guard openBuildTab() else { return .fail("the Map tab did not open") }
            _ = tapID("city-more", wait: 3, search: true)
            guard let list = find(wait: 3, { (h: Hit) -> Bool in h.id == "build-show-list" }) else { return .fail("no list button: " + tabState()) }
            let real: XCUIElement = app.buttons["build-show-list"].firstMatch
            guard tapID("build-show-list") else { return .fail("the list button could not be tapped at \(list.frame), shown \(list.shown)") }
            guard has("build-show-map", wait: 5) else {
                return .fail("the list did not open after a tap at \(list.frame), hittable \(real.isHittable), now: " + tabState())
            }
            guard tapID("build-show-map"), openMapPanel() else { return .fail("the map did not come back") }
            return health("property list")
        }
        step("build: Buy land shows the districts and buys the plot for cash") {
            guard openBuildTab(), tapID("build-buy-plot", wait: 4) else { return .fail("Buy land did not open") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "plot-district-Outskirts" }, wait: 6, search: true) != nil else { return .fail("no districts on the land map: " + signature().text) }
            _ = tapID("plot-district-Outskirts", search: true)
            guard tapID("plot-continue", wait: 3, search: true) else { return .fail("no See this plot button") }
            guard tapID("plot-read", wait: 6, search: true) else { return .fail("no Read the contract button: " + signature().text) }
            guard tapID("contract-pay-cash", wait: 6, search: true) else { return .fail("no pay at once choice on the contract: " + signature().text) }
            guard tapID("contract-continue", wait: 3, search: true) else { return .fail("no button to buy at once") }
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "plot-ways" }) != nil else { return .fail("the plot page did not open after buying: " + signature().text) }
            return health("plot page")
        }
        step("build: running the build yourself starts a project") {
            guard has("plot-ways", wait: 2) || (openBuildList() && tapWhere(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("build-plot-") }) && has("plot-ways", wait: 4)) else { return .fail("no plot to build on") }
            guard tapID("plot-build", search: true) else { return .fail("the design screen did not open") }
            guard tapThroughBuildSteps() else { return .fail("the build steps did not lead to who builds it") }
            guard tapID("build-continue", wait: 6, search: true) else { return .fail("no Run it myself choice: " + signature().text) }
            guard let status = find(wait: 8, { (h: Hit) -> Bool in h.id == "project-status" }) else { return .fail("the project page did not open after starting: " + signature().text) }
            if !status.label.localizedCaseInsensitiveContains("permit") { return .fail("the project does not say it waits for the permit: " + status.label) }
            return health("project page")
        }
        step("build: the project appears under construction in the list") {
            guard openBuildList() else { return .fail("no Build list") }
            return find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-project-") }) != nil ? .pass() : .fail("no project row in the Build list")
        }
        step("build: a building opens with its use, rent, insurance and upgrade") {
            guard openBuildList(), tapWhere(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-building-") }) else { return .fail("no building row to open") }
            guard find(wait: 5, { (h: Hit) -> Bool in h.id == "building-overview" }) != nil else { return .fail("the building page did not open: " + signature().text) }
            for id in ["building-usage", "building-insured", "building-upgrade"] where find(wait: 2, { (h: Hit) -> Bool in h.id == id }) == nil && bringIn({ (h: Hit) -> Bool in h.id == id }, wait: 2, search: true) == nil {
                return .fail("missing \(id) on the building page")
            }
            return health("building page")
        }
        step("build: Rent to the town sets a rent and the building says it is rented") {
            guard tapID("building-rent", wait: 3, search: true) else { return .skip("no rent button on the building page") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "rent-slider" }, wait: 4, search: true) != nil else { return .fail("no rent slider") }
            guard tapID("rent-apply", wait: 3, search: true) else { return .fail("no apply button on the rent page") }
            guard let usage = find(wait: 4, { (h: Hit) -> Bool in h.id == "building-usage" }) else { return .fail("the usage line is gone") }
            return usage.label.contains("Rented to the town") ? .pass() : .fail("usage says: " + usage.label)
        }
        step("build: a production line opens the factory page with automatic selling") {
            guard find(wait: 2, { (h: Hit) -> Bool in h.id.hasPrefix("building-line-") }) != nil || bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("building-line-") }, wait: 2, search: true) != nil else { return .skip("no production line in this game") }
            guard tapPrefix("building-line-", wait: 3), has("factory-status", wait: 5) else { return .fail("the factory page did not open: " + signature().text) }
            guard bringIn({ (h: Hit) -> Bool in h.id == "factory-auto-sell" }, wait: 3, search: true) != nil else { return .fail("no automatic selling switch: " + signature().text) }
            snap("build-factory")
            let checked = health("factory page")
            _ = tapBack()
            return checked
        }
        step("build: Back returns to the Build list") {
            guard tapBack() else { return .fail("no Back button") }
            return find(wait: 4, { (h: Hit) -> Bool in h.id == "build-show-map" || h.id == "city-more" || h.id == "build-buy-plot" }) != nil ? .pass() : .fail("Back did not land on Build: " + signature().text)
        }
    }

    func testT26_BuildEmpty() {
        step("build: a new player is told what a plot is and can buy one") {
            guard goTab("Map") else { return .fail("no Map tab") }
            _ = openMapPanel()
            guard find(wait: 6, { (h: Hit) -> Bool in h.id == "build-empty" }) != nil else { return .fail("no empty state on the Map tab: " + signature().text) }
            guard tapID("build-buy-plot", wait: 3), find(wait: 6, { (h: Hit) -> Bool in h.id == "plot-continue" }) != nil else { return .fail("Buy land did not open") }
            return health("buy land", clip: false)
        }
    }

    func testT27_CityMap() {
        step("map: the free buildings filter lists places that fit a business") {
            guard goTab("Map"), tapID("city-search", wait: 6), tapID("city-filter-forRent", wait: 3), tapID("city-list", wait: 4) else { return .fail("no map filter or list: " + signature().text) }
            guard tapWhere(wait: 6, search: true, { (h: Hit) -> Bool in h.id.hasPrefix("city-row-free-") }) else { return .fail("no free building to rent: " + signature().text) }
            guard has("city-place", wait: 5) else { return .fail("the place did not open: " + signature().text) }
            snap("city-place")
            return health("city map", clip: false)
        }
        step("map: closing a place opened from the list returns to the list") {
            guard goTab("Map") else { return .fail("no Map tab") }
            if has("city-place-close", wait: 1) { _ = tapID("city-place-close") }
            if has("build-overview-close", wait: 1) { _ = tapID("build-overview-close") }
            guard tapID("city-list", wait: 4), tapPrefix("city-row-free-", wait: 6) else { return .fail("no free place in the list: " + signature().text) }
            guard tapID("city-place-close", wait: 6) else { return .fail("the place card did not open: " + signature().text) }
            guard has("city-filter-all", wait: 5) else { return .fail("closing the card did not return to the list: " + signature().text) }
            return tapID("city-list", wait: 4) && has("city-layer-customers", wait: 4) ? .pass() : .fail("the Map button did not leave the list: " + signature().text)
        }
        var address = ""
        step("map: renting the place makes it mine") {
            guard has("city-place", wait: 3) else { return .skip("no place is open") }
            guard tapPrefix("city-rent-", wait: 4) else { return .skip("no business can rent this place") }
            guard let sign = find(wait: 5, { (h: Hit) -> Bool in h.id == "stay-rent" && h.type == .button }) else { return .fail("the AirStay listing did not open: " + signature().text) }
            hold(sign, 1.8)
            if popupUp(1), has("confirm-go") { _ = tapID("confirm-go") }
            if let receipt = find(wait: 4, { (h: Hit) -> Bool in h.id == "receipt" }) { tapCenter(receipt) }
            guard goTab("Map") else { return .fail("no Map tab") }
            guard tapID("city-search", wait: 4), tapID("city-filter-mine", wait: 3), tapID("city-list", wait: 4) else { return .fail("no Mine filter: " + signature().text) }
            guard let row = find(wait: 6, { (h: Hit) -> Bool in h.id.hasPrefix("city-row-mine-") }) else { return .fail("the rented place is not listed as mine: " + signature().text) }
            address = String(row.label.prefix(while: { $0 != "," }))
            return address.isEmpty ? .fail("the row has no address") : .pass()
        }
        step("map: the rented place is in AirStay") {
            guard !address.isEmpty else { return .skip("nothing was rented") }
            guard openPhoneApp("AirStay") else { return .fail("AirStay did not open: " + lastOpenWhy) }
            _ = tapWhere(wait: 4, { (h: Hit) -> Bool in h.label == "Rented" })
            return onScreenText(address) || bringIn({ (h: Hit) -> Bool in h.label.contains(address) }, wait: 4, search: true) != nil ? .pass() : .fail("AirStay does not show " + address + ": " + signature().text)
        }
    }
}
