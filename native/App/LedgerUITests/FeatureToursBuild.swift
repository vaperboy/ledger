import XCTest

extension FeatureToursTests {

    private func openBuildTab() -> Bool {
        guard goTab("Map") else { return false }
        return find(wait: 6, { (h: Hit) -> Bool in h.id == "build-buy-plot" }) != nil
    }

    func testT25_Build() {
        step("build: the tab lists the property and offers Buy a plot") {
            guard openBuildTab() else { return .fail("the Map tab did not open on its list: " + tabState()) }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-building-") }) != nil else { return .fail("no finished building in the list: " + signature().text) }
            return health("build tab")
        }
        step("build: the list button shows every property and the pin goes back to the map") {
            guard openBuildTab() else { return .fail("the Map tab did not open") }
            guard let list = find(wait: 3, { (h: Hit) -> Bool in h.id == "build-show-list" }) else { return .fail("no list button: " + tabState()) }
            let real: XCUIElement = app.buttons["build-show-list"].firstMatch
            guard tapID("build-show-list") else { return .fail("the list button could not be tapped at \(list.frame), shown \(list.shown)") }
            guard has("build-show-map", wait: 5) else {
                return .fail("the list did not open after a tap at \(list.frame), hittable \(real.isHittable), now: " + tabState())
            }
            guard tapID("build-show-map"), has("build-buy-plot", wait: 5) else { return .fail("the map did not come back") }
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
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "plot-build" }) != nil else { return .fail("the plot page did not open after buying: " + signature().text) }
            return health("plot page")
        }
        step("build: running the build yourself starts a project") {
            guard has("plot-build", wait: 2) || (openBuildTab() && tapWhere(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("build-plot-") }) && has("plot-build", wait: 4)) else { return .fail("no plot to build on") }
            guard tapID("plot-build", search: true) else { return .fail("the design screen did not open") }
            guard tapID("build-continue", wait: 6, search: true) else { return .fail("no Choose who builds it button") }
            guard tapID("contract-runner-myself", wait: 6, search: true) else { return .fail("no Run it myself choice: " + signature().text) }
            guard let status = find(wait: 8, { (h: Hit) -> Bool in h.id == "project-status" }) else { return .fail("the project page did not open after starting: " + signature().text) }
            if !status.label.localizedCaseInsensitiveContains("permit") { return .fail("the project does not say it waits for the permit: " + status.label) }
            return health("project page")
        }
        step("build: the project appears under construction in the list") {
            guard openBuildTab() else { return .fail("no Build list") }
            return find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-project-") }) != nil ? .pass() : .fail("no project row in the Build list")
        }
        step("build: a building opens with its use, rent, insurance and upgrade") {
            guard openBuildTab(), tapWhere(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-building-") }) else { return .fail("no building row to open") }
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
            return find(wait: 4, { (h: Hit) -> Bool in h.id == "build-buy-plot" }) != nil ? .pass() : .fail("Back did not land on Build: " + signature().text)
        }
    }

    func testT26_BuildEmpty() {
        step("build: a new player is told what a plot is and can buy one") {
            guard goTab("Map") else { return .fail("no Map tab") }
            guard find(wait: 6, { (h: Hit) -> Bool in h.id == "build-empty" }) != nil else { return .fail("no empty state on the Map tab: " + signature().text) }
            guard tapID("build-buy-plot", wait: 3), find(wait: 6, { (h: Hit) -> Bool in h.id == "plot-continue" }) != nil else { return .fail("Buy land did not open") }
            return health("buy land", clip: false)
        }
    }
}
