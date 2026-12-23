import XCTest

extension FeatureToursTests {

    private func openBuildTab() -> Bool {
        guard goTab("Build") else { return false }
        return find(wait: 6, { (h: Hit) -> Bool in h.id == "build-buy-plot" }) != nil
    }

    func testT25_Build() {
        step("build: the tab lists the property and offers Buy a plot") {
            guard openBuildTab() else { return .fail("the Build tab did not open on its list: " + tabState()) }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id.hasPrefix("build-building-") }) != nil else { return .fail("no finished building in the list: " + signature().text) }
            return health("build tab")
        }
        step("build: Buy a plot lists the districts and buys the plot for cash") {
            guard openBuildTab(), tapID("build-buy-plot", wait: 4), popupUp(3) else { return .fail("the plot sheet did not open") }
            guard bringIn({ (h: Hit) -> Bool in h.id == "plot-district-Outskirts" }, wait: 3, search: true) != nil else { return .fail("no districts in the plot sheet: " + signature().text) }
            _ = tapID("plot-district-Outskirts", search: true)
            guard tapID("plot-continue", wait: 3) else { closePopup(); return .fail("no Continue on the plot sheet") }
            guard tapID("contract-pay-cash", wait: 6, search: true) else { return .fail("no cash choice on the contract details: " + signature().text) }
            guard tapID("contract-continue", wait: 3) else { return .fail("no button to buy for cash") }
            guard find(wait: 8, { (h: Hit) -> Bool in h.id == "plot-build" }) != nil else { return .fail("the plot page did not open after buying: " + signature().text) }
            return health("plot page")
        }
        step("build: running the build yourself starts a project") {
            guard has("plot-build", wait: 2) || (openBuildTab() && tapWhere(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("build-plot-") }) && has("plot-build", wait: 4)) else { return .fail("no plot to build on") }
            guard tapID("plot-build"), popupUp(3) else { return .fail("the build sheet did not open") }
            guard tapID("build-continue", wait: 3) else { closePopup(); return .fail("no Continue on the build sheet") }
            guard tapID("contract-runner-myself", wait: 6, search: true) else { return .fail("no I run it choice: " + signature().text) }
            guard tapID("contract-continue", wait: 3) else { return .fail("no start button") }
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
            guard tapID("building-rent", wait: 3, search: true), popupUp(3) else { return .skip("no rent button on the building page") }
            guard find(wait: 3, { (h: Hit) -> Bool in h.id == "rent-slider" }) != nil else { closePopup(); return .fail("no rent slider") }
            guard tapID("rent-apply", wait: 3) else { closePopup(); return .fail("no apply button on the rent sheet") }
            _ = waitPopupGone(4)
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
            guard goTab("Build") else { return .fail("no Build tab") }
            guard find(wait: 6, { (h: Hit) -> Bool in h.id == "build-empty" }) != nil else { return .fail("no empty state on the Build tab: " + signature().text) }
            guard tapID("build-buy-plot", wait: 3), popupUp(3) else { return .fail("Buy a plot did not open the sheet") }
            let sheet: R = health("buy plot sheet", clip: false)
            closePopup()
            return sheet
        }
    }
}
